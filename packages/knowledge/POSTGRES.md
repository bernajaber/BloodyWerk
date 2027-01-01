# PostgreSQL knowledge checks

The eleven optional tests in `postgres_fixture_tests.blood` use the disposable, local PostgreSQL 17 service provisioned by `packages/cloudstore/scripts/test-postgres.sh`. They need the fixture's temporary CA, port, generated password and absolute psql executable. They never read production storage settings. Without the fixture they are explicitly skipped, and no parity row counts one as evidence until it has run.

## Linux gate

The Linux storage job runs these tests after cloudstore tests and before the fixture is removed. Run the same job locally with `./packages/cloudstore/scripts/test-postgres.sh` after provisioning the documented dependencies.

The existing launcher sets `BLOOD_NO_VERDICT_CACHE=1` and exports the four `BLOODYWERK_CLOUDSTORE_TEST_` variables ending in `PSQL`, `PORT`, `CA` and `PASSWORD`. Require eleven executed and passed tests with no skips. No application account or existing database is needed.

Each connection uses certificate verification to reach `127.0.0.1` as `werk_fixture` in `werk_cloudstore_fixture`. Its transaction checks TLS, UTF-8, the fixture marker, and that the current role has neither superuser nor row-policy bypass privileges. All DDL and rows are rolled back in the same connection. The tests exercise tenant isolation with forced policies enabled, thread-count migration, repaired event JSON and checksums, project filtering, strict and fallback full-text queries, visibility, chronology and timestamp bounds.

One test indexes a conversation with a 12,000-character tool result. The search hit points to turn two. The native history reader receives SQL summaries and a single turn, then checks compact and expanded output without a full-history load. The test also checks incomplete legacy turn numbers, out-of-range reads and isolation by visibility and account.

The indexed-history fixture also runs prepared thread searches. It checks an exact connector and subnet, context removal, an OR fallback, exclusions, an empty allowlist, two NUL-separated filenames, per-thread deduplication, turn selection and the result limit. Backfill attempts with the wrong original text or a hidden thread leave the row unchanged. A valid backfill updates the missing text once and restores the full-text match.

Two tests cover memory. One deletes a named project's memory and keeps its sibling. The other upgrades, searches, approves, edits and undoes. A shared check rolls back a legacy upgrade to a savepoint, retries it twice, checks the original document, writer, proposal and search index, then repeats the upgrade in a second tenant. It deletes one named project's entries, cards and history twice and checks that a sibling project, an unrelated log stream and the other tenant survive.

## Host statements

`postgres_thread_count_backfill()` returns one update for an existing tenant-scoped thread log schema. Run it within each tenant's transaction after binding `app.account_id`. It leaves forced row policies enabled.

`postgres_thread_rows(messages)` returns indexed rows for a vector of message JSON strings in the usual envelope. Each row contains `idx`, the normalized full `body`, bounded `search_text`, `turn_num` and nullable `occurred_at`. The host supplies the account, thread id and visibility.

`postgres_thread_window()` expects the trusted view `authorized_thread_messages` to enforce the caller's visibility and expose those columns along with `account_id` and `thread_id`. Bind thread id, nullable turn number, offset and limit. A null turn requests summaries. The `page` column is the JSON result for `ThreadArchive.read_window`. Missing or partially numbered histories return JSON null. Apply the same authorization checks before any fallback to a full read.

Use `postgres_thread_search()` over the same authorized view with a generated English `search_tsv` column. Bind the query, a nullable `text[]` of thread ids and a limit from 1 to 50. Null ids allow every visible thread and an empty array allows none. The statement returns the best matching message in each thread, including a headline, rank and optional turn number. Strict matches take precedence. If none match, plain queries can use a ranked fallback. A negated term disables that fallback.

Use `postgres_thread_text_backfill()` as a host maintenance operation inside a writable tenant transaction. Bind one thread id and the JSON array returned by `postgres_thread_rows` for that thread. The host can split the array into batches after assigning the original message indices. This statement updates only visible rows with null search text and unchanged bodies. It returns the indices actually updated. A retry after a successful repair returns no rows.

`postgres_memory_upgrade(document, now, secrets)` and `postgres_group_removal(scope)` return an RPC envelope holding a fixed `statement` and a JSON `parameter`. After checking the envelope and the caller's authorization, bind the parameter as the single `jsonb` argument. Run the statement inside a tenant transaction using a trusted schema search path, with `app.account_id` set and row security enabled. Keep both operations private to the host.

Pass the original legacy memory document to the upgrade with the current epoch time in milliseconds and the host's protected values. It validates the rows before preparing the parameter. The claim on `meta` and both inserts run atomically. Existing ids and the source document survive retries. The result gives `migrated`, `entries` and `proposals` counts. Removal requires a group scope and returns counts of deleted entries, proposals and revisions. The host owns the workspace deletion transaction and any retry after an interrupted deletion.

`postgres_memory_projection()` returns the select body for a security-barrier view over a trusted memory schema. The host supplies the account and allowed visibility tags. As in the upstream local mode, an empty visibility setting allows all tags. An explicit empty access list must short-circuit in the host before executing the statement.

`postgres_event_search()` returns a fixed PostgreSQL statement. Resolve `events` to an existing access-controlled view through a trusted search path. Bind the query text, optional source type, inclusive start and end milliseconds, and result count as five parameters. The query ranks strict hits ahead of any fallback and requires two distinct normalized matches for fallback. The host controls the transaction, read-only role, statement timeout and visibility.

These statements cover selected operations over an existing schema. The native implementation does not provision the complete Werk schema or launch a PostgreSQL server. The standalone fixture exercises a small compatible schema. The local test pairs stay partial until their complete upstream scenarios have run on the intended backend.

## Reading and changing individual memories

For an authorized memory search use `postgres_memory_find(query, now)`. The query has the same validation as `memoryFind`, including limits, time, scopes and visibility options. The host sets `app.account_id` and any additional visibility restrictions in its transaction. Authorize the exact scopes before passing a request. This operation can include named projects that never appear in the general SQL view. An explicit empty `visibilities` array matches no rows. Bind the returned `parameter` as the statement's single `jsonb` argument. Results have one `data` column. The query tries strict full-text matches first, then a ranked OR search when there is no negation. Empty searches list pinned entries first, then the most recently updated entries.

`postgres_memory_edit(context, request, now, secrets)` plans one change with the same validation, authorship and revision logic as the local store. Use a trusted `PostgresMemoryContext` built from authorized tenant rows. Bind its identity, membership and provenance separately from the tool request. Use epoch milliseconds for `now`. The actor can be `user`, `thread:<id>` or `dream:<id>`. An omitted source defaults to the actor. The host may include a rejection reason in `context.reason`.

| Request action | Request fields | Trusted rows to supply |
| --- | --- | --- |
| `apply` or `propose` | `scope` and `change` | Current `entry` for updates or removals |
| `approve` or `reject` | Proposal `id` and optionally a revised `change` for approval | Pending `proposal`, current target `entry` for approval of an update or removal, current group and thread membership for named projects |
| `undo` or `revert` | `entryId` and `version` | Current `entry` when present and the complete `history` from `memory/history.jsonl` for this id in increasing version order. Supply any other authorized historical scopes as `history_scopes` after a move |

As with migration, execute only the returned fixed statement with its single bound `jsonb` parameter. Read and commit in the same tenant transaction. The returned `result` object has `applied` and `value`. A successful removal or rejection can return a null value. When `applied` is false, refresh the entry, proposal and history before deciding whether the request still applies. A stale card, conflicting insert, changed entry or inconsistent restore log leaves the database untouched. Discard unsent plans when the caller cancels. Keep plan parameters private because they can include the original memory and its history.

The edit transaction exercises approval of a migrated proposal, a web-cited edit, undo, removal, restoration, proposal rejection, and retries against stale snapshots. It also checks the complete search path, including expiration at the time boundary and two distinct project scopes with the same encoded key.

## Reading account records

Call `postgres_memory_read(request, now)` with an authorized management request. The underlying SQL returns one column named `result`. It uses the account and visibility restrictions set by the host. An absent `scopes` filter addresses the authorized account. Supplying `scopes: []` matches nothing. Apply the host's workspace permissions before making a call. Keep this API separate from the model-facing SQL tool.

| Action | Additional input | Result |
| --- | --- | --- |
| `get` | `id` | A stored entry or SQL null |
| `scopes` | | Active counts by complete scope, excluding entries expired by `now` |
| `proposal` | `id` | A stored proposal or SQL null |
| `proposals` | Optional `status` defaults to `pending` | Matching cards in creation order |
| `history` | Entry `id` | Revisions in log order |
| `changes` | Optional `actor`, inclusive `since` and positive `limit` | Newest matching revisions first with a default limit of 100 |
| `reads` | | A dictionary of counts and last-read times by entry id |
| `snapshot` | | A version 2 memory document with entries in update order and proposals in creation order |

A revision may contain two different visibility labels after a move. The host must authorize both sides of the move. The SQL visibility check covers both. The scope filter on a change uses the resulting scope, falling back to the previous scope for removals. Revisions use the `seq` column of `log_entries` to preserve order at equal timestamps.

Run `postgres_memory_expire(now)` as the account owner before reading proposals and after decisions. Pending cards expire when more than seven days old. The pass keeps all other pending cards and the 200 most recently decided cards. The edit planner also checks expiry directly.

Use `postgres_memory_note_reads(ids, now)` after a successful lookup. Supply only authorized ids that were actually read. The statement increments the current counters in `documents` under `memory/reads.json`, using the `versions` sequence. Missing, hidden, stale and expired entries contribute no reads. Repeated ids are counted separately. A failed telemetry write must leave a successful lookup intact.

## Transferring memories

Use `postgres_memory_adopt(entries, reason, now, secrets)` for validated imports. Each input is an entry JSON string. Invalid rows and rows containing a protected value are omitted. Existing ids remain untouched, and accepted entries retain their dates, versions and writers. The returned `entries` array and corresponding log records follow the order of accepted input. A retry that inserts nothing returns an empty array.

Use `postgres_memory_rescope(source, target, reason, now)` to move entries and pending proposals. Authorize both scopes first. Each moved entry gains one revision and retains its text, dates and writer. The destination determines implicit visibility, and an explicit visibility remains in effect. Decided proposals stay in the old scope. The result includes separate `entries` and `proposals` counts.

The marked fixture checks read counts, equal timestamps, history visibility across scope moves, expiration at the week boundary, retention of 200 decisions, idempotent imports, per-account snapshots and proposal moves in additional rolled-back transactions.

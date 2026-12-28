# PostgreSQL knowledge checks

The three optional tests in `postgres_fixture_tests.blood` use the disposable, local PostgreSQL 17 service provisioned by `packages/cloudstore/scripts/test-postgres.sh`. They need the fixture's temporary CA, port, generated password and absolute psql executable. They never read production storage settings. Without the fixture they are explicitly skipped, and none is a parity mapping.

## Linux gate

Inside the cloudstore fixture script, after the cloudstore tests and before its exit trap removes the service, run the following from the repository root.

```sh
"$compiler" --frozen test packages/knowledge/postgres_fixture_tests.blood --engine native --timeout 180
```

The existing launcher sets `BLOOD_NO_VERDICT_CACHE=1` and exports the four `BLOODYWERK_CLOUDSTORE_TEST_` variables ending in `PSQL`, `PORT`, `CA` and `PASSWORD`. Require three executed and passed tests with no skips. No application account or existing database is needed.

Each connection uses certificate verification to reach `127.0.0.1` as `werk_fixture` in `werk_cloudstore_fixture`. Its transaction checks TLS, UTF-8, the fixture marker, and that the current role has neither superuser nor row-policy bypass privileges. All DDL and rows are rolled back in the same connection. The tests exercise tenant isolation with forced policies enabled, thread-count migration, repaired event JSON and checksums, project filtering, strict and fallback full-text queries, visibility, chronology and timestamp bounds.

The second test uses a separate transaction to index a conversation with a 12,000-character tool result. The search hit points to turn two. The native history reader receives SQL summaries and a single turn, then checks compact and expanded output without a full-history load. The test also checks incomplete legacy turn numbers, out-of-range reads and isolation by visibility and account.

The third test also runs a second transaction with the same fixture checks. It rolls back a legacy upgrade to a savepoint, retries it twice, checks the original document, writer, proposal and search index, then repeats the upgrade in a second tenant. It deletes one named project's entries, cards and history twice and checks that a sibling project, an unrelated log stream and the other tenant survive.

## Host statements

`postgres_thread_count_backfill()` returns one update for an existing tenant-scoped thread log schema. Run it within each tenant's transaction after binding `app.account_id`. It leaves forced row policies enabled.

`postgres_thread_rows(messages)` returns indexed rows for a vector of message JSON strings in the usual envelope. Each row contains `idx`, the normalized full `body`, bounded `search_text`, `turn_num` and nullable `occurred_at`. The host supplies the account, thread id and visibility.

`postgres_thread_window()` expects the trusted view `authorized_thread_messages` to enforce the caller's visibility and expose those columns along with `account_id` and `thread_id`. Bind thread id, nullable turn number, offset and limit. A null turn requests summaries. The `page` column is the JSON result for `ThreadArchive.read_window`. Missing or partially numbered histories return JSON null. Apply the same authorization checks before any fallback to a full read.

`postgres_memory_upgrade(document, now, secrets)` and `postgres_group_removal(scope)` return an RPC envelope holding a fixed `statement` and a JSON `parameter`. After checking the envelope and the caller's authorization, bind the parameter as the single `jsonb` argument. Run the statement inside a tenant transaction using a trusted schema search path, with `app.account_id` set and row security enabled. Keep both operations private to the host.

Pass the original legacy memory document to the upgrade with the current epoch time in milliseconds and the host's protected values. It validates the rows before preparing the parameter. The claim on `meta` and both inserts run atomically. Existing ids and the source document survive retries. The result gives `migrated`, `entries` and `proposals` counts. Removal requires a group scope and returns counts of deleted entries, proposals and revisions. The host owns the workspace deletion transaction and any retry after an interrupted deletion.

`postgres_memory_projection()` returns the select body for a security-barrier view over a trusted memory schema. The host supplies the account and allowed visibility tags. As in the upstream local mode, an empty visibility setting allows all tags. An explicit empty access list must short-circuit in the host before executing the statement.

`postgres_event_search()` returns a fixed PostgreSQL statement. Resolve `events` to an existing access-controlled view through a trusted search path. Bind the query text, optional source type, inclusive start and end milliseconds, and result count as five parameters. The query ranks strict hits ahead of any fallback and requires two distinct normalized matches for fallback. The host controls the transaction, read-only role, statement timeout and visibility.

These statements cover selected operations over an existing schema. The native implementation does not provision the complete Werk schema or launch a PostgreSQL server. The standalone fixture exercises a small compatible schema. The local test pairs stay partial until their complete upstream scenarios have run on the intended backend.

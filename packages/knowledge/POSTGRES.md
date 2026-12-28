# PostgreSQL knowledge checks

The three optional tests in `postgres_fixture_tests.blood` use the disposable, local PostgreSQL 17 service provisioned by `packages/cloudstore/scripts/test-postgres.sh`. They need the fixture's temporary CA, port, generated password and absolute psql executable. They never read production storage settings. Without the fixture they are explicitly skipped, and none is a parity mapping.

## Linux gate

Inside the cloudstore fixture script, after the cloudstore tests and before its exit trap removes the service, run the following from the repository root.

```sh
"$compiler" --frozen test packages/knowledge/postgres_fixture_tests.blood --engine native --timeout 180
```

The existing launcher sets `BLOOD_NO_VERDICT_CACHE=1` and exports the four `BLOODYWERK_CLOUDSTORE_TEST_` variables ending in `PSQL`, `PORT`, `CA` and `PASSWORD`. Require three executed and passed tests with no skips. No application account or existing database is needed.

Each test connects with certificate verification to `127.0.0.1` as `werk_fixture` in `werk_cloudstore_fixture`. The transaction checks TLS, UTF-8, the fixture marker, and that the current role has neither superuser nor row-policy bypass privileges. All DDL and rows are rolled back in the same connection. The tests exercise tenant isolation with forced policies enabled, thread-count migration, repaired event JSON and checksums, project filtering, strict and fallback full-text queries, visibility, chronology and timestamp bounds.

## Host statements

`postgres_thread_count_backfill()` returns one update for an existing tenant-scoped thread log schema. Run it within each tenant's transaction after binding `app.account_id`. It leaves forced row policies enabled.

`postgres_memory_projection()` returns the select body for a security-barrier view over a trusted memory schema. The host supplies the account and allowed visibility tags. As in the upstream local mode, an empty visibility setting allows all tags. An explicit empty access list must short-circuit in the host before executing the statement.

`postgres_event_search()` returns a fixed PostgreSQL statement. Resolve `events` to an existing access-controlled view through a trusted search path. Bind the query text, optional source type, inclusive start and end milliseconds, and result count as five parameters. The query ranks strict hits ahead of any fallback and requires two distinct normalized matches for fallback. The host controls the transaction, read-only role, statement timeout and visibility.

These statements cover selected operations over an existing schema. The native implementation does not provision the complete Werk schema or launch a PostgreSQL server. The standalone fixture exercises a small compatible schema. The local test pairs stay partial until their complete upstream scenarios have run on the intended backend.

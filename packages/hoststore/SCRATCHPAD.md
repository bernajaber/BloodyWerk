# Account scratchpads

Call `store.scratchpad(method, args)?` on the account's current
`hoststore.Storage` handle. Use the same method names and JSON argument
arrays as [the task scratchpad API](../tasks/README.md). Trusted storage
code may also call `snapshot` or `pruneExpired` with `[]`. Never expose those
maintenance operations through an unrestricted dispatcher.

The result uses the task API's JSON envelope. A stale entry version returns
`SCRATCHPAD_VERSION_CONFLICT` with both versions. Storage failures propagate
as `hoststore.Failure`. The storage adapter reads the clock and the current
account's document itself. It publishes against the stamp from that read,
then returns the result. If another writer committed first, it rereads the
document, checks preconditions again and retries up to eight attempts.
After eight races it reports `RevConflict`. A connection failure can leave
the commit outcome unknown. Read the current state before retrying an append.

The existing account document named `scratchpad.json` holds the complete v1
state on either local files or PostgreSQL. This uses the same migration,
account isolation and copy path as other account documents. Updating the
state rewrites one document. Large or contended pads share that cost.
Unchanged reads, invalid requests and stale entry versions leave its revision
alone. The desktop keeps its current profile and scratchpad routing.

`store.import_scratchpad(folder)?` imports the `scratchpad.json` of an older
profile folder once. It returns the pad and entry counts, or `None` if the
account has ever saved a scratchpad. The file stays unchanged. As in Werk, a
file with only `pads` or only `entries` is enough and its version is ignored.
An invalid file is logged and a later start tries it again. No app calls it
yet.

## Verification

The upstream declarations at `packages/host/test/scratchpad-storage.test.ts`
lines 82 and 265 each need three distinct native observations. The memory
and file cases are in [tasks](../tasks/scratchpad_backend_tests.blood).
The [PostgreSQL cases](scratchpad_postgres_tests.blood) use the existing
marked PostgreSQL fixture. The [writer tests](scratchpad_race_tests.blood)
also check competing creates, unguarded appends, a second account and
retention of an invalid previous revision. The same
checks for upstream lines 381, 432 and 495 run on PostgreSQL and on local files.

For a local disposable cluster set `BLOODYWERK_HOSTSTORE_EMBEDDED_BIN`
to an absolute PostgreSQL 17 binary directory containing `initdb` and
`postgres`. Set `BLOODYWERK_HOSTSTORE_EMBEDDED_PSQL` to an absolute
compatible `psql` executable. The fixture generates temporary TLS material
and credentials, launches the server on loopback and shuts it down after
each test. Alternatively use the marked container fixture. Select exactly
one fixture mode. Without either fixture the PostgreSQL tests skip, and
the two three-backend declarations cannot receive equivalent status.

~~~sh
BLOOD_NO_VERDICT_CACHE=1 scripts/build-queue.sh .local/toolchain/blood --frozen test \
  packages/tasks/scratchpad_backend_tests.blood \
  packages/hoststore/scratchpad_postgres_tests.blood \
  packages/hoststore/scratchpad_race_tests.blood --engine native --timeout 180
~~~

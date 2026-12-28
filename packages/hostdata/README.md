# Local host storage

`hostdata` supplies record collections, UTF-8 documents, JSON Lines streams,
conversation logs and binary objects. The host can also use these stores as
its checkpoint destination. Selection of that destination is explicit.
Existing desktop and CLI profiles keep their usual storage paths.

## Choose a store

* `memory()` keeps an owned snapshot in the caller. Reuse the same backend
  for successive opens. A clone is a separate snapshot.
* `files(root)` opens an existing private directory or creates a private
  leaf under an existing parent. The parent and root must be under the
  caller's control. Use a different root per trust boundary. A bucket
  prefix separates key names within one trusted backend.
* `open(backend, specs)` opens a local view of selected collections. Edit
  with `put` or `replace`. `commit` sends only changed records, explicit
  deletions and order changes. `commit_strict` additionally checks saved
  revisions under the write lock and reloads on conflict. Use `reload`
  for changes from other writers. Changes and cursors belong to one run.
* Use `begin_batch` and `end_batch` around related commits. To defer the
  outermost batch, retain the value returned by `completion()` and pass
  it to `end_batch_after`. `try_flush_after` reports whether the queue
  drained. Use `resolve` on completion and `flush_after` to wait for it
  and persist in order. An unrelated gate cannot release the write.
* Files use checked relative names, no-follow reads of regular files,
  a stable writer lock and durable atomic replacement. A collection batch
  becomes visible through one snapshot replacement. Streams are rewritten
  on append so a torn line cannot be silently joined to another entry.
  Individual files, including each complete stream, are limited to 64 MiB.
  These APIs assume a trusted directory hierarchy. Protect the root from
  concurrent renames or edits by unrelated processes.

## Embed a local host

Create a `hostdata.memory_profile()` or open a `hostdata.file_profile(folder)`.
Call `host.open_storage(profile, data_dir, cache_parent, cwd)` with absolute
paths and a trusted, disposable cache parent outside the data and project
directories. Use `host.storage_call` for the supported local workspace,
preference, memory and usage methods. `host.storage_send` queues message
attachments and runs a turn with caller-supplied model options.
`host.storage_record` and `host.storage_spend` use the host's usage ledger.

Each session works in a fresh private directory. The ordinary data folder
keeps a stable `host-id` and a `threads` directory. Between turns, call
`host.checkpoint_storage(mut session, mut profile)` to publish. On normal
shutdown call `host.close_storage(mut session, mut profile)`. This publishes
and removes the working directory. A failed publication retains the working
copy for inspection or retry. Use `host.discard_storage(mut session)` only
when abandoning those edits. Reopen file profiles to see another process's
checkpoint. A stale writer receives an error before replacement.

The durable image is a single private file limited to 64 MiB including
base64 overhead. It is plaintext local data. Keep it outside shared and
synced folders. Uncheckpointed work depends on the live cache. A crash can
leave a private cache directory to clean up. Serialize calls within each
session and checkpoint only idle, completed turns.

Only the local project binding collection carries folder paths. Reopening
requires the same host ID and a project path within the caller's selected
workspace to restore a binding. Account rows, memory, event metadata and
usage are checked for the known private roots. Attachment contents are
opaque user data. Credentials, permission rules, live queues, tool execution
state and local worktrees are outside this adapter. Worktree projects and
unfinished conversations cannot be checkpointed. Local retirement also
requires every queue to be empty under the workspace snapshot lock.
Ordinary sync can leave queued messages on disk. The adapter uses the
existing portable workspace projection, which intentionally omits local
runtime and per-thread model state.

## Shared windows and maintenance

`workspace.open_shared` and `workspace.refresh_shared` maintain each
window's selected thread while observing a common index. `shared_events`
rechecks the cached transcript revision independently of sidebar refresh.

`remote.measure_local` and `remote.optimize_local` act on a complete local
blob tree. Use `OptimizeOptions { dry_run: true }` to count work without
writes, or `limit_threads` to cap the number of distinct thread IDs with
work. A limit of zero covers all IDs. Orphan collection still considers
every manifest and uses a five-minute grace window by default. Run
maintenance only on an idle, complete local tree. An incomplete cache could
be missing references. Conflicting compressed copies, unreadable indexes
and malformed manifests fail closed. The optimizer durably installs new
gzip files, indexes and manifests before retiring originals. `flush_to_blobs`,
`hydrate_eager`, `hydrate_thread` and
`copy_for_fork` apply the local transfer allowlist.

## Named GCS objects

`gcs_store(bucket_name)` selects Werk's named-object JSON API. Supply
`GcsTransport` to execute the generated relative paths. The transport owns
the trusted origin, credentials and response limit. The package never looks
up a platform token, reads a profile or selects a cloud endpoint. The local
fixture uses a disposable loopback listener and a synthetic bearer. Existing
deployments keep their configured storage and sync indexes.

Use `gcs_get`, `gcs_put`, `gcs_list`, `gcs_delete` and `gcs_delete_prefix`
with `bucket()` or `account_bucket(id)`. Reads represent a missing object
as `.None`. Deleting a missing object succeeds. Bulk deletion uses the same
canonical directory boundary as the local backend, validates all pages
before issuing a delete and stops at the first failed deletion. There is no
transaction across objects.

Provide `GcsMetadata(api)` or `LocalMetadata(backend)` when calling
`list_blob_metadata(scope, prefix)`. GCS reads size and MD5 from every
listing page without downloading media. The memory provider reports size,
MD5 and SHA-256. The file provider returns `.None` because it has no
metadata index. A supported empty listing returns `.Some([])`. MD5 is
reported only for interoperability with the listing format.

## Verification

Run from the repository root with Blood 0.0.25. The following serial group
uses the same cooperative queue for each compiler invocation.

```sh
root=$(git rev-parse --show-toplevel)
export queue="$root/scripts/build-queue.sh"
export blood="$root/.local/toolchain/blood"
BLOOD_NO_VERDICT_CACHE=1 "$queue" /bin/bash -ec '
  for package in hostdata workspace remote host
  do
    "$queue" "$blood" --frozen check "packages/$package"
    "$queue" "$blood" --frozen lint "packages/$package"
  done
  "$queue" "$blood" --frozen test packages/hostdata --engine native
  "$queue" "$blood" --frozen test packages/workspace/shared_reader_tests.blood --engine native
  "$queue" "$blood" --frozen test packages/remote/local_storage_tests.blood packages/remote/optimize_tests.blood --engine native
  "$queue" "$blood" --frozen test packages/host/local_storage_tests.blood --engine native --timeout 120
'
```

The tests use private temporary fixtures, a loopback model and a loopback GCS service.
At upstream revision `81ba23b4a2e256d3b30e9b628ad0676ee753e8ae`,
`parity/pairs/host-data.tsv` and `parity/pairs/host-objects.tsv` propose 20 single-declaration matches.

| Host suite | Pairs here | Remaining declarations |
| --- | ---: | --- |
| data-store | 7 | None |
| storage-contract | 1 | Eight parameterized contracts |
| blob-store | 5 | One contract reviewed separately for all three stores |
| shared-data | 0 | Desktop and settings own all four original pairs |
| optimize-storage | 5 | None |
| storage | 2 | None |

The blob contract has three separate Blood tests for the in-memory, file
and prefixed stores. See `tools/caseguard/expansions.tsv` for their exact
bindings. All three must pass for that one declaration to count.
The eight storage contracts exercise the memory and file implementations
here without original-pair rows. PostgreSQL is separate.
When reviewing originals, select all three shared
workspace tests together because they share a module-level project. The
blob suite starts its loopback server in a file-wide hook. The storage
contract file starts an embedded PostgreSQL cluster even for its standalone
file-version case. Pair rows identify the candidate assertions. Only the
separate reference runner can record an original verdict.

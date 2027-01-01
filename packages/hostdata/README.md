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

## Boot a stored port

An embedding shell can keep its normal `host.Services` and
`host.HostLifecycle` providers. Move the session and the same profile into
one owner and arrange to release that handle even if startup fails.

```blood
let session = host.open_storage(profile, data_dir, cache_parent, cwd)?
let owner = host.storage_owner(move session, move profile)
defer host.release_storage_owner(move owner)
let port = owner.boot()?
```

`owner.boot()` calls `host.boot_host` once. Its lifecycle forwards MCP
callbacks to the shell and calls `host.close_storage` on startup failure
or disposal. If boot requests a delayed start, pass the scheduled ticket
back to `port.mcp_timer(ticket)`. Serialize access. Send a trusted, in-process
`protocol.RpcPeer` call frame to `owner.receive(mut port, frame)`. Deliver
each `pushes` entry to the peer before the final `reply`. Malformed or
closed calls return empty frames. A denied method returns an RPC error.

The stored port accepts project creation, workspace and settings reads,
thread opening, session and event reads, message sending, file lookup
and reading, thread context and Git state. It buffers up to 20,000 events
or 16 MiB per call. A buffer overflow cancels progress and requires a
refresh. It projects event and session notifications plus replies, hiding
known cache, data and working paths outside folder and checkout bindings
and the system and message fields of model context. The caller still
controls trusted project bindings and user content. Keep this port local.

Call `owner.dispose(mut port)?` on every exit after boot. Its boolean
reports MCP shutdown. The storage checkpoint runs synchronously outside
the MCP timeout. Always check `owner.result()?` separately for the
updated profile or a failed storage close. `owner.retry()?` retries
publication. Only `owner.discard_after_failure()?` explicitly abandons a
failed cache. Reopen the file profile after a conflict. Releasing the
owner frees the handle and leaves any unclosed cache untouched.

## Move a snapshot

Provide `remote.LocalSnapshot` to use the workspace's project binding
rules and the local file inventory. Transfer only between trusted, idle
stores. For a durable destination, stage its data and publish separately.

```blood
provide { remote.LocalSnapshot } {
    let snapshot = hostdata.export_snapshot(source, from_dir)?
    let next = hostdata.profile_data(destination)
    let expected = hostdata.generation(destination)
    let counts = hostdata.import_snapshot(mut next, snapshot, .Merge, to_dir)?
    hostdata.publish_profile(mut destination, expected, move next)?
    counts
}
```

The opaque version 1 handle stays in process. It carries projects, thread
metadata, saved conversations, selected local documents and memory and
usage streams. Selection, private host bindings, live journals and caches
stay behind. Merge takes newer thread metadata and longer event and log
sequences independently, fills missing settings and keeps existing files.
Replace resets project and thread membership and order, and overwrites
supplied documents, transcripts and files. It retains the destination's
matching folder and checkout bindings. It does not purge unrelated files
or histories. This local transfer has no remote manifest or tombstone feed.

Omit the final directory arguments to skip file transfer. With explicit
directories the snapshot accepts eligible files up to 10 MiB each and
32 MiB total. Larger entries are skipped. Inspect `snapshot_files` and
the returned counts. Each destination file is installed separately and
may remain even if a subsequent file or profile publication fails.

Ordinary snapshots omit credentials. An explicit `export_with_auth` and
`import_with_auth` pair requires trusted callbacks for the source and
destination. Only recognized string maps in `auth.json` are supported.
Rejected and unchanged transformations fail closed. The handle then
contains plaintext temporarily. Never log, serialize or share it. Tests
use synthetic prefix functions. The package supplies no secret cipher.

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
  "$queue" "$blood" --frozen test packages/remote/local_snapshot_tests.blood packages/remote/local_storage_tests.blood packages/remote/optimize_tests.blood --engine native
  "$queue" "$blood" --frozen test packages/host/storage_port_tests.blood packages/host/local_storage_tests.blood packages/host/portable_host_tests.blood --engine native --timeout 120
'
```

The tests use private temporary fixtures, a loopback model and a loopback GCS service.
At upstream revision `81ba23b4a2e256d3b30e9b628ad0676ee753e8ae`,
`parity/pairs/host-data.tsv` and `parity/pairs/host-objects.tsv` propose 24 single-declaration matches.

| Host suite | Pairs here | Remaining declarations |
| --- | ---: | --- |
| data-store | 7 | None |
| storage-contract | 1 | Eight contracts reviewed separately for three backends |
| blob-store | 5 | One contract reviewed separately for all three stores |
| shared-data | 0 | Desktop and settings own all four original pairs |
| host-paths | 1 | None |
| optimize-storage | 5 | None |
| snapshot | 3 | None |
| storage | 2 | None |

The blob contract has three separate Blood tests for the in-memory, file
and prefixed stores. See `tools/caseguard/expansions.tsv` for their exact
bindings. All three must pass for that one declaration to count.
Each of the eight storage contracts has one Blood test for files and one for
memory here. The PostgreSQL tests are in `packages/hoststore`. The same table
binds the three tests of each contract.
When reviewing originals, select all three shared
workspace tests together because they share a module-level project. The
blob suite starts its loopback server in a file-wide hook. The storage
contract file starts an embedded PostgreSQL cluster even for its standalone
file-version case. The original path test imports the host, protocol and
local sandbox, disables catalog loading and installs a fake runtime. The
snapshot suite uses memory storage, local temporary files and prefix
ciphers. Pair rows identify the candidate assertions. Only the separate
reference runner can record an original verdict.

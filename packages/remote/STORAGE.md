# Signed-in account storage

A native host can use this adapter when it needs direct access to one account's durable records. It targets the [account storage route](../../apps/server/API.md) over the existing HTTPS transport. The desktop's explicit upload, download and background synchronization flows still use the [sync engine](SYNC.md). Opening this adapter never switches the active local profile or starts a transfer.

## Open a handle

1. Show the server and signed-in account from `accountStatus`. Require the user to choose the account and finish its first explicit upload or enable automatic sync and wait for its initial synchronization. Downloading a local copy alone leaves the account in its initial pending state.
2. Pass that result's `serverUrl` and `connectionTag` as `StorageLogin` with the same trusted application root to `open_remote_storage`. The handle belongs to that server, account, vault slot and login session.
3. Call `remote_storage_call` with an operation and its JSON array of arguments. The result is the JSON value inside the successful server response. A native `StorageFailure` carries a short message and a machine-readable code.
   For up to 64 read-only operations, pass a list of `StorageQuery` values to `remote_storage_read_many`. The owner takes one account lock and checks the vault once. Up to eight requests run together, and answers retain their input order. Each query accepts up to 64 KiB of arguments and 8 MiB of response data. A failed request or more than 64 MiB in total rejects the whole batch.
4. Close each watcher with `close_storage_watch` and the handle with `close_remote_storage`. Reopen after a sign-out, server switch or account change. A stale handle cannot read the previous session's cache.

The API is available to trusted native code only. It adds no generic browser or host RPC. Keep account selection and consent in the caller. Never expose a storage handle to an extension or accept an arbitrary tuple from a web request. Use the existing sync engine for transfers that need sanitizing, conflict handling or a local merge. A storage write transmits exactly the selected application data.

## Operations and conflicts

| Area | Behavior |
| --- | --- |
| Workspace | Read projects, threads, selection and collection versions. Supply `expectedRev` for conditional batches. `REV_CONFLICT` returns the attempted record kind, ID and expected revision, with an optional actual revision if the row still exists. Reload before offering a retry. |
| Conversations | Read full logs or event pages. A full `threadLog.write` sends a suffix based on the last confirmed version and falls back to the complete replacement only when the server explicitly reports drift. Use `threadLog.writePatch` directly for a conditional change that must never replace another writer's version. |
| Journals and leases | Append or clear journal entries independently of the saved suffix. `threadLog.recover` runs on the server. `remote_storage_session` returns a display-only view with events, pending journal, size, version and an optional sanitized error. A failed read preserves the selected thread without starting a runtime or attempting recovery. |
| Documents and logs | Read and write application documents, set damaged ones aside, and append or replace log streams. Private account files, credential names, absolute paths and traversal are rejected. |
| Attachments | Use the protocol's canonical `$bytes` representation for eligible attachment keys. Set `StorageOptions.blobs` to false to disable this family. |
| Scratchpads | Always read a fresh view. An entry with a stale `expectedVersion` returns `SCRATCHPAD_VERSION_CONFLICT` with its matching pad, key and versions. The server controls creation and expiration times. Snapshot restoration is local only. |

A 401 is confirmed with the same account's session endpoint before clearing it. A failed or contradictory confirmation leaves the login in place. The transport rejects active credentials in raw data, escaped JSON strings and decoded attachment bytes. It passes authorization through standard input and removes private request files on both success and failure. Values of 16 KiB and larger use gzip by default. The storage route accepts up to 25 MiB on the wire. The client also limits uncompressed requests to 64 MiB. Use the sync engine for attachments close to the wire limit.

## Cache and notifications

Identical reads share a single in-flight request. Cacheable replies expire after two seconds by default, with limits of 256 entries and 16 MiB. Turn off retention with `cache_ttl_ms: 0`. Mutations invalidate matching reads before and after the request, including ambiguous failures. `invalidate_remote_storage` can expire all replies, one category or a single thread. A generation check keeps a late read from repopulating the cache.

The default timeout is 60 seconds per attempt. Only reads retry a network failure, timeout or HTTP 502, 503 or 504 response, up to twice by default. Review the server state after a failed mutation before issuing another one.

Opening a watcher requires a separate live automatic sync grant. Poll `poll_storage_watch` from the owner's event loop. Each poll reads a bounded chunk and checks account ownership before delivery. A watcher suppresses its own origin, combines changes over 200 ms, falls back from the sync stream to the legacy stream on 404, and catches up after a dropped connection. Closing the watcher or withdrawing consent stops the connection. A watcher only invalidates reads. It never applies updates or uploads a local snapshot.

## Verification

The Blood fixtures use generated profile directories, fake credential stores and IPv4 loopback listeners. Set `BLOODYWERK_SERVER_TEST_BIN` to an absolute path to a freshly built `server.main` to exercise PKCE, independent accounts, scratchpads, compressed writes, competing edits, journals, leases, binary attachments and the 50-thread burst against the native server. The burst measures client process resident memory and elapsed time. The packaged server uses its local storage backend. No hosted login, deployed provider or live database is required.

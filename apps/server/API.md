# Server HTTP API

The server accepts origin-form HTTP/1 requests. Send one request per connection. The paths below require one `Authorization: Bearer <token>` header or the `rokura_session` cookie, except health, `GET /api/capabilities`, `POST /api/pair`, the sign-in and MCP OAuth routes, web files and `/_preview/kit/`. A bearer that is present is the only identity: a wrong one does not fall back to the cookie. A cookie-only request that changes something needs JSON, `X-N8N-Loop-API` or `Sec-Fetch-Site: same-origin`, else it gets 403. For host calls, host events, turns and cancellation also send `X-N8N-Loop-API: 2`. A client below the minimum API version gets HTTP 426. The server returns the current version in the same header.

Send UTF-8 JSON objects with distinct keys unless a route specifies a form or binary body. Prefer `Content-Type: application/json`. The HTTP error shape is `{"error":"…" }`. A missing or invalid bearer gets 401 with `WWW-Authenticate: Bearer`. Host and storage invocations can return HTTP 200 with `{"ok":false,"error":"…" }`. Always check `ok` on RPC results. Treat credentials, authorization codes, conversation records and response bodies as sensitive.

## Health, identity and sessions

| Method and path | Response or effect |
| --- | --- |
| `GET /healthz`, `GET /api/health` | Reads and validates the registry. Returns `{"ok":true}` or 503 with `{"ok":false}`. Both paths support `HEAD`. A valid operator, device or session can add `?verbose=1` for `apiVersion`, `signIn`, `storage` and, when the platform exposes them, `memoryMb.rss` and `memoryMb.peakRss`. Only the operator can see `connections` with `open`, `streams` and `max`. The count includes the health request itself. Storage is `local`, `postgres`, `gcs` or `postgres-gcs`. |
| `GET /api/capabilities` | Public. Returns `local:false`, `telemetryDisabled:true` and `signIn`. Pairing adds `ownMachine:true` and optionally `serverFolders`. Account modes add `storageRpc:true`. When the operator enables text-only turns the reply includes `serverTurns:true`. |
| `GET /api/me` | Returns `{"paired":true}` in pairing mode or `{"account":{…},"session":{…}}` for a signed-in account. |
| `POST /api/sign-out` | Revokes the calling device or session, clears its cookies and closes its event streams. Operator rotation is a configuration change. |
| `POST /api/pairings` | Pairing mode only. Issues `{"code":"012345","expiresAt":…}`. Up to 32 codes may be pending. Each expires after 10 minutes and works once. |
| `POST /api/pair` | Pairing mode only. Needs no bearer. Send `{"code":"012345","name":"Laptop"}` to receive `{"token":"…","device":{…}}`. Store the new bearer securely. |
| `GET /api/devices`, `DELETE /api/devices/<id>` | Pairing mode only. List paired devices or revoke one. Device fields are `id`, `name`, `pairedAt` and nullable `lastSeenAt`. |
| `GET /api/sessions`, `DELETE /api/sessions/<id>` | Account modes only. List or revoke sessions belonging to this account. Fields are `id`, `accountId`, `device`, `createdAt` and `lastSeenAt`. |

Times are Unix milliseconds. Last-seen updates are throttled to about once per minute. Only the pairing and sign-in responses return a new bearer. Neither device nor session listings include token digests.

After an unexpected request failure, an operator's verbose health response includes `errors` with `error_source: "cloud_http"`, `handled: true` and a process-local `count`. The counter resets at restart. It never contains messages, request paths, headers or account IDs. Devices and account sessions do not see this counter. HTTP 500 responses use a fixed error message.

## Account login

The auth routes need no bearer, unless the server has the Google-only login bearer described in [README.md](README.md). Then they need that bearer or the operator bearer.

1. Generate a fresh random PKCE verifier, 43–128 unreserved ASCII characters. Derive a base64url SHA-256 challenge without padding. Call `GET /auth/start?redirect=<url-encoded-return-uri>&challenge=<challenge>&device=<name>`. The redirect defaults to `/`. The return URI must be a single-slash local path or an HTTP callback at `localhost` or `127.0.0.1`. Fragments, credentials and existing `code` parameters are refused. Store an independent client state in the return URI and verify it on return.
2. In Google mode follow the redirect to Google in a browser. Google returns to `GET /auth/google/callback?state=…&code=…`. In local test mode the response contains a form. Submit `state`, `email` and optionally `name` to `POST /auth/local` as `application/x-www-form-urlencoded`. Login state expires in 10 minutes.
3. The server redirects to the supplied return URI with a fresh `code`. Within 60 seconds send `POST /auth/token` with `{"code":"…","verifier":"…"}`. A failed proof consumes the code. The reply contains `token`, `account` and `session`. Accounts are keyed by issuer and subject. Use the returned session bearer on subsequent requests.

## Host calls and events

`POST /api/call` accepts one case-sensitive method name and its positional argument array.

```json
{"name":"getWorkspace","args":[]}
```

With neither `FOLDERS` nor a text model configured, a workspace has `local: false`, an empty `placements` array and the default draft target `activePlacement: "cloud"`. Full workspace updates carry the same fields. An empty list means there is no available runner. Repository metadata can be organized before configuring a provider. Always check `serverTurns` and `cloudProjects` independently before requesting either feature.

For ordinary host calls the server checks `protocol.names()`, rejects `protocol.local_only(name)`, enforces the per-mode method policy, validates `protocol.parse_args` and passes the encoded argument array to `host.call(name,args,root,cwd)`. A successful call returns `{"ok":true,"value":…}`. A binary value uses `{"$bytes":"AQID"}` with standard base64. Clients cannot set `root` or `cwd`. The account or owner determines both paths. In cloud modes the same public scratchpad calls use the account storage adapter after the same method and argument checks.

On a server without `FOLDERS`, `getSettings`, `updateSettings` and `settingsChanged` report `daytona.managed:true`, because only the operator connects a cloud provider. Without a text model the default placement is also `cloud`, whatever the profile saved. The server does not save an API key or a token, because it cannot encrypt them yet. Such a call returns `ok:false` and saves nothing.

See `portable` and `workspace_mutation` in [rpc.blood](rpc.blood) and `scratchpad_rpc` in [scratchpad.blood](scratchpad.blood) for the default method list. It covers workspace and thread management, settings and catalog reads, local file and preview operations, scratchpad, reviews and selected knowledge operations. Upstream desktop-only calls and private host operations such as `appendEvents`, `runTurn` and automatic dispatch are inaccessible even through `EXTRA_METHODS`. Desktop model entry points such as `send`, `sendMessage`, `sendToThread`, `messageThread`, `startThread` and `askBtw` are always blocked. Use the opt-in text-only turn route. Process launch is outside the default list. The operator can explicitly extend the list in pairing mode. An `mcp` grant allows global list, remove, disable and save operations only. A saved server must use a plain HTTPS URL without credentials, query, fragment, headers or templates. Local commands, project configuration and browser login are excluded. Folder sources and custom worktree locations must stay within `FOLDERS`. Repository sources must be HTTPS URLs without inline credentials.

Subscribe to `GET /api/events` using a client that supports bearer headers. The server starts a `text/event-stream` with `: connected` and sends `data: {"name":"workspaceChanged","payload":…}` frames for native workspace changes. Other names include `sessionChanged`, `settingsChanged` and `scratchpadChanged`. A scratchpad change identifies the affected `padId` or sends an empty object after expiry cleanup. Refresh the entries after receiving the notice. A nonempty session event history is replaced with `events:[]` and `eventsOmitted:true`. Use `threadEventsSince` or `getSession` to refresh it.

Core events arrive as `{"name":"event","payload":[…]}` in sequence order. Streamed text and tool output wait up to a 16 ms frame, and a turn boundary flushes the pending events. Connections receive every thread in their account by default. With `GET /api/events?threadId=t`, only thread `t` sends streamed chunks. Other threads still send their status changes.

After a disconnect, request `threadEventsSince` with the last received sequence. The server keeps the latest turn in memory for up to ten minutes, 16,384 events or 4 MiB. It checks the account and stored transcript before replaying individual chunks. An expired, replaced or restarted stream uses the compacted log. Replace the local transcript when the response has `resumed:false`.

When `setViewState` commits a change, subscribers on the same account receive `viewStateChanged` with `{key,value}`. A null value means the key was removed. Identical writes and failed requests send no notice. Reconnect with `getViewState` to read the complete map.

In account modes, `GET /api/sync/events` carries change notices such as `data: {"scope":"thread","threadId":"t1","origin":"laptop"}`. Scopes include `workspace`, `thread`, `documents` and `all`. Send the same non-secret `X-Werk-Origin` on the stream and writes to suppress the writer’s own notices. The server also accepts `X-Loop-Origin`. Both headers must agree when present. Each account sees only its own changes. Streams emit comment heartbeats about every 25 seconds. Reconnect and refresh state or the manifest after a disconnect. There is no event replay cursor.

`memoryCleanup` waits for a model and answers when the tidy ends, without a time limit. Two workers run these calls and `discoverProjectMemory`, which needs an operator opt-in. Other requests are answered meanwhile. A review sends `projectMemoryDiscoveryProgress` events. `cancelProjectDiscovery`, or a new review of the same project, ends a review that runs or waits. Closing the connection does not end a run. A call that arrives during a turn or a managed project call starts when that one ends.

## Text-only turns

Check `GET /api/capabilities` for `serverTurns:true`. The default configuration returns HTTP 403 on both turn routes. In account modes use a session bearer. A pairing-mode operator or device can use the shared owner profile. Keep the bearer on every request, including a separate `GET /api/events` subscription. Include `X-N8N-Loop-API: 2` throughout.

Send `POST /api/turn` to start or resume a conversation. The prompt must contain non-whitespace text and be at most 32,768 UTF-8 bytes. Only `prompt`, `threadId` and `projectId` are accepted. IDs use ASCII letters, digits, dots, underscores or hyphens and have a 200-byte limit. Omit the thread ID to start a new conversation. With no project ID the host selects an existing project or creates an isolated project when needed.

```json
{"prompt":"Summarize the last two messages.","threadId":"t1"}
```

The POST stays open while a worker runs the trusted operator-selected model for one text step with no tools. The server sends progress to the account’s host event stream as `data: {"name":"event","payload":…}`, including core events such as `turn.started` and `turn.finished`. A completed POST returns the host envelope. Check both `ok` and `value.status`. A successful result contains `threadId`, `status:"completed"` and `text`. Other statuses include `failed` and `cancelled`. On a lost response, refresh the session and thread before sending another prompt.

Send `POST /api/turn/cancel` with `{}` using the exact bearer that started the turn. The reply is `{"ok":true,"value":true}` when a matching turn received the cancellation request. Otherwise `value` is false. A caller disconnect, session revocation, server shutdown or the 120-second deadline also requests cancellation. A provider may already have received the prompt.

One turn or managed cloud operation can run at a time across the service. Overlapping turns and most writes to the active account return HTTP 409. Health checks and event subscriptions remain available. The service allows ten starts per rolling minute, then returns HTTP 429 with `Retry-After: 60`. In cloud mode a changed account revision during inference prevents publishing over the newer index and returns HTTP 409. Inspect the native conversation and sync manifest before retrying.

## Portable account sync

These routes require a signed-in account session. Sync protocol version 1 is separate from host API version 2. For a resumable transfer, compare the manifest, send missing blobs and thread logs, send metadata, then read the manifest again. The server tolerates interrupted batches. Each accepted request checks all supplied entries before publishing its index.

| Method and path | Payload or result |
| --- | --- |
| `GET /api/sync/manifest` | Returns `version:1`, `recordCounts`, `threads` keyed by ID with `version`, `events` count and `updatedAt`, `blobs` keyed by path with `size` and `sha256`, and optional `tombstones` grouped by collection and ID. |
| `GET /api/sync/meta` | Returns `version:1`, `collections` with `projects` and `threads` arrays, `documents` mapping names to strings and `logs` mapping names to entry arrays. |
| `POST /api/sync/meta` | Send `version:1` and `collections`, optionally `documents`, `logs` and `mode`. Returns counts named `records`, `documents` and `logEntries`. |
| `POST /api/sync/threads` | Send `version:1` and `threads` keyed by ID, each with `history` and `events` arrays. The input also accepts `messages` in place of `history`. Returns counts `written` and `skipped`, ID arrays `writtenIds`, `skippedIds`, `unchangedIds`, `conflictedIds`, and per-thread `versions`. |
| `POST /api/sync/threads/fetch` | Send `{"ids":["t1","t2"]}`, up to 500 IDs. Returns `{"version":1,"threads":{…},"versions":{…}}` from the same read, omitting missing IDs. Limit each response to 96 MiB of thread data. |
| `PUT /api/sync/blob?key=<encoded-key>` | Send raw bytes to create or replace a blob. Returns `{"ok":true,"bytes":…}`. |
| `GET /api/sync/blob?key=<encoded-key>` | Returns raw bytes or 404. |
| `POST /api/sync/blobs-batch` | Send `{"version":1,"blobs":{"themes/demo/icon.png":"AQID"}}`. Returns `written` and `bytes`. Base64 must use the standard alphabet. |
| `GET /api/snapshot`, `POST /api/snapshot` | A combined version 1 metadata object with `threads` and optional base64 `blobs`. POST merges missing or newer data and returns counts. Large blobs are omitted from export, so use the manifest and raw routes for a complete transfer. |

A minimal merge can send these two requests in order.

```json
{"version":1,"mode":"merge","threads":{"t1":{"history":[],"events":[]}}}
```

```json
{"version":1,"mode":"merge","collections":{"projects":[{"id":"p1","name":"Sample"}],"threads":[{"id":"t1","projectId":"p1","title":"First thread","updatedAt":1000}]},"documents":{},"logs":{}}
```

Merge is the default. Metadata updates compare `updatedAt` and respect tombstones. Existing records without timestamps win ties. Collection documents such as bots, todos and MCP servers merge independently by ID or key, preserving newer items. `preferIncoming:true` allows concurrent settings changes to update display fields. Recovery files, local sync state and caches are excluded from portable documents and logs. Ordinary logs keep the longer entry list.

Thread merges keep an existing history of equal or greater length by default. For an edit, send `preferIncoming:true` and an object `baseEventCounts` with the previously observed count for each ID. A shorter incoming log requires that count to match. The Blood server also supports `baseVersions`, an optional object mapping each ID to the revision last read, with zero meaning absent. Use it to detect concurrent writes of any length. A stale version or tombstone prevents the write. Each skipped ID is classified as unchanged or conflicted. The unchanged classification compares counts, so clients with an uncertain base should fetch and compare the events.

`mode:"replace"` on metadata replaces each supplied collection and tombstones missing rows in that collection. Supplied documents and nonempty logs overwrite their counterparts. On the thread route, replace overwrites supplied histories only. A snapshot import always merges.

Blob keys must be safe relative paths under `threads/`, `themes/`, `skills/`, `bots/` or `preview-assets/`. Hidden components, traversal, credential filenames, thread browser data, thumbnail caches and top-level thread JSON or journal files are refused. Documents such as `auth.json` and `mod-secrets.json` are rejected. The server cannot identify arbitrary secrets in free text. Exclude credentials and machine-specific data before uploading.

The server publishes immutable SHA-256 objects before replacing the index atomically. In cloud modes each registry and index write checks the previous revision. HTTP 409 indicates a concurrent update. A cold account cache downloads missing objects as needed. Each object read verifies the size and digest. Sync limits are 64 MiB of index data, 100,000 object references including the cloud scratchpad, 2 GiB of referenced payloads per account, 64 MiB per normalized thread, 25 MiB per blob or decoded blob batch and 16 MiB per document. Inline snapshot blobs are capped at 10 MiB each and 32 MiB combined. Disk quotas must also account for derived search data, interrupted writes and the native host profile.

### Native workspace integration

The first host workspace request imports portable project and thread metadata plus event arrays. Once a native workspace exists, a committed metadata or thread change also refreshes it and publishes workspace and session notices. Document-only writes never invoke the host. A conditional edit can rewind an existing native thread only if its public events still match the previous server history and it has no outstanding local work. The server computes and stores this comparison privately. Uploaded folder paths are never bound to the host. Model history, credentials, unrelated documents and scripts remain passive.

When a host already has the latest account revision, a thread upload refreshes only the histories the server accepted. Metadata and history can arrive separately. If a log arrives first, the host uses its events to advance a lagging `nextSeq` locally and preserves any higher watermark. It leaves the stored portable row intact until the next metadata update. A native rename or pin advances the portable row timestamp even when the conversation activity time stays fixed.

Deleting a synced row or replacing a collection does not command the native host to delete its own workspace or files. A failed local refresh leaves a durable pending marker for the next workspace request. `X-Bloodywerk-Workspace: pending` on a successful upload means the transport commit succeeded. On incompatible records or divergent histories, reads show the existing workspace with `X-Bloodywerk-Workspace: conflict`. Workspace mutations are blocked until the uploaded data is reconciled. Inspect and preserve both histories before replacing any conflicting entry.

Successful native workspace mutations export only changed rows and event histories to sync. A fork copies the matching provider history prefix. Editing an earlier message removes the superseded suffix, including all provider messages when editing the first turn. Steered input stays with its original turn. Active writer leases, unflushed journals and unmatchable histories block these edits before the native host changes state. Other updates retain existing model history. The native workspace and the account index are separate commits. A storage failure after a native mutation can require reconciliation. Re-read the workspace and manifest before retrying a write.

When an account calls `deleteThread`, `deleteProject` or `deleteWorkspaceGroup` through `/api/call`, a live writer or unfinished journal on a thread due for removal blocks the request. The server removes logs and blob keys only for thread IDs removed by the workspace commit. Group deletion clears ordinary membership and removes unused pins. A similar prefix, an ambiguous legacy name or a missing metadata row alone cannot authorize cleanup. Other references to the same bytes remain valid.

A directory sync or extension cleanup can fail after a workspace deletion takes effect. The server rechecks the requested removal, any detached children and the remaining group memberships. It retries the workspace directory sync before publishing a verified deletion and still returns the original error. If it cannot confirm the deletion, it leaves the account data intact.

The local account backend attempts to save a pending deletion in its private sync directory before replacing the account index. If publication stops after the record is durable, the next account access verifies the record against the original or already published index and finishes cleanup. A mismatched record stops access to protect newer edits. If neither write reaches disk, the two stores may still need reconciliation. Refresh the workspace and manifest before retrying.

## Storage RPC

The account store can pack repeated context sections and observation prefixes and suffixes inside a private `packedHistoryV1` object. Every API returns expanded provider messages. Existing plain histories remain readable. `threadLog.size` measures bytes on disk. Response limits also apply to the expanded records. Older server binaries cannot read the packed objects, so use an expanded account snapshot when moving to an older server.

Send `POST /api/storage` with `{"op":"workspace.load","args":["projects"]}`. Arguments are positional. An empty result is represented by `value:null`. The following operations are available in account modes.

| Group | Operations and arguments |
| --- | --- |
| `workspace.` | `load(kind)`, `collectionVersion(kind)`, `write(batch)`, `nextEpoch()`, `flush()`. Kinds are `projects`, `threads` and device-local `selection`. Selection is omitted from portable metadata. Writes persist synchronously. |
| `documents.` | `read(name)`, `version(name)`, `write(name,text)`, `setAside(name)`. Set-aside copies are excluded from portable metadata. |
| `logs.` | `streams(prefix)`, `read(name)`, `append(name,entries)`, `replace(name,entries)`. |
| `blobs.` | `list(prefix)`, `get(key)`, `put(key,{"$bytes":"AQID"})`, `delete(key)`, `deletePrefix(nonemptyPrefix)`. |
| `threadLog.` | `ids()`, `read(id)`, `readHistory(id)`, `readEvents(id)`, `readEventsWithMeta(id)`, `readEventTail(id,limit)`, `readEventsBefore(id,seq,limit)`, `readEventsBySeqs(id,seqs)`, `version(id)`, `eventsVersion(id)`, `size(id)`, `remove(id)`. |
| `threadLog.` writes | `write(id,data)`, `writeBatch([{id,data}])`, `writePatch(id,patch)`. Data contains `history` and `events`. Partial patches require `baseVersion`, `msgFrom`, `evtFrom`, `messages` with `body` values, and `events`. A stale patch returns `{"applied":false}`. |
| `threadLog.` recovery | `journalIds()`, `journal(id)`, `appendJournal(id,entry)`, `clearJournal(id)`, `recover(id,options)`. Entries contain `events` and optionally `checkpoint:{at,messages,pending}`. Recovery honors `excludeLeaseOwner` and `eventsOnly`, preserves incomplete checkpoints and closes interrupted turns. |
| `threadLog.` leases | `acquireLease(id,owner,ttlMs)`, `releaseLease(id,owner)`, `releaseOwnerLeases(owner)`, `leaseOwner(id)`, `leaseInfo(id)`, `writtenElsewhere(id,now,excludeOwner)`. The server uses its own clock. TTL is 1–3,600,000 ms. Leases coordinate writers within an account. |
| `threadLog.` search | `search({query,threadIds?,limit?})` and `backfillSearchText({threadIds?})` use persisted derived text. Search uses local substring matching with a 128 MiB scan budget and at most 50 results. |
| `scratchpad.` | `listPads`, `getPad`, `upsertPad`, `deletePad`, `readEntries`, `upsertEntry`, `appendEntry` and `deleteEntry` map to the corresponding public host methods with the same arguments. `snapshot()` returns `{pads,entries}` with all active entries. `pruneExpired()` removes expired entries and returns the count. Both take an empty argument array. |
| Other | `tombstones(kind?)`, `pruneTombstones(beforeMs)`, `compact()`. Compaction removes unreferenced local object and search files. Remote immutable objects are retained. |

Scratchpad entries expire according to the server clock. Pass `expectedVersion:0` to create a new entry or the last observed version to update one. A conflict returns `ok:false` with `code:"SCRATCHPAD_VERSION_CONFLICT"`, `padId`, `key`, `expected` and `actual`. A missing entry has version zero. For example, a new entry can be written with this request.

```json
{"op":"scratchpad.upsertEntry","args":[{"padId":"notes","key":"one","content":"First note","expectedVersion":0}]}
```

The server does not accept a scratchpad restore document, profile path or pruning timestamp. Scratchpad data is separate from `/api/snapshot` and `documents.*`. Use `{"op":"scratchpad.snapshot","args":[]}` to export it. Cloud storage limits the document to 64 MiB and scratchpad arguments to 16 MiB. Cloud updates also send an `all` notice to other sync origins.

A workspace write checks all `expectedRev` values before changing the index. A failed comparison returns `ok:false` with `code:"REV_CONFLICT"`, `kind`, `id`, `expected` and `actual`. A missing row has `actual:null`. Clients supply the new row revisions.

```json
{"op":"workspace.write","args":[{"projects":{"put":[{"id":"p1","name":"New title","rev":2}],"delete":[],"expectedRev":{"p1":1},"order":["p1"]}}]}
```

## Managed cloud projects

The [operator configuration](README.md#optional-managed-cloud-projects) controls access for individual Google accounts. An eligible account sees `cloudProjects: true`, `cloudWorktreeTransfer: 1` and boolean `cloudExec`, `cloudExecStream` and `cloudTerminal` flags in `GET /api/capabilities`. Use the account session bearer. Login and operator bearers cannot run projects.

### Project calls

Use `POST /api/call` and the version 2 header. The account worker handles these methods separately from generic host dispatch. It validates the public argument tuples and rejects unknown top-level fields. The first argument is always a project ID. Once the account turned Cloud on, a synced project's first checkout, preview, branch or worktree request makes its machine. Before that, every call here except `resetCloud` returns `CLOUD_PAUSED`, and its message names Settings. A request with a bad argument, an unknown folder or `"local"` placement makes none. `{"name":"setupCloud","args":["project-id",[]]}` makes it ahead of time. Before a machine exists, worktree status describes the planned checkout and listing the root gives the project's folders. For a folder, the opted-in desktop supplies a verified binding.

| Method | Remaining arguments and behavior |
| --- | --- |
| `setupCloud`, `setCloudSecretFiles` | One empty file list. Nonempty lists are denied. Setup prepares the project and an empty selection clears the selection. |
| `cloudSecretCandidates` | None. The server returns `[]`. Only a desktop scans a registered folder. |
| `resetCloud` | None. Destroys the project's sandbox, including its cloud worktrees. Repeated reset is safe. |
| `cloudPreviewUrl` | A port from 1 through 65535. Only credential-free provider HTTPS links are returned. |
| `getWorktreeStatus`, `fetchBranches`, `pullCurrent` | Optional `"cloud"` placement. Pulls are fast-forward only. |
| `checkDefaultBranch` | Optional `"cloud"` placement and force flag. Fetches at most once every five minutes unless forced. Never pulls automatically. |
| `listBranches`, `listLocalBranches`, `checkoutLocal` | Werk branch tuples with cloud placement. Optional repository selectors are source names. |
| `createWorktree` | A worktree input with optional `branch`, `from`, `existing`, `name` and `placement`. No adoption of caller paths. |
| `renameWorktree`, `reorderWorktrees`, `removeWorktree` | Respectively a cloud tree ID and title, an ordered subset of IDs, or an ID and removal options. Forced removal can discard edits. |
| `syncCurrent`, `mergeCurrent`, `syncWorktree`, `mergeWorktree` | Standard sync or merge input, with a cloud tree ID for linked worktrees. Integration requires a clean checkout and a single repository. The server will not auto-commit changes. |
| `sendWorktreeToCloud`, `openCloudWorktreeLocally` | A worktree ID plus the desktop's versioned transfer envelope described below. |

A `cloudTransfer` object alongside `name` and `args` is allowed only for the three desktop-bound operations. Setup accepts `{sourceId,url,branch}` for an existing folder source. Uploads carry `{version:1,repository,branch,baseBranch,base,head,bundle,patch,skipped}`. Download requests carry `{version:1,repository,head}` with an empty head for a new link. The response is `{version:1,repository,branch,base,head,bundle,dirty}`. Bundle and patch are canonical standard base64, at most 4 MiB combined after decoding. The [desktop client](../../packages/remote/README.md#cloud-host-requirements) converts a download to a local `WorktreeResult`. No endpoint accepts a server folder for these operations.

For a project containing only ordinary folder sources without Git metadata, the machine starts with empty guest folders. `{"name":"setupCloud","args":["p",[]],"cloudTransfer":{"scratch":true}}` asks for the same. Each source needs a distinct safe name. The provider creates those folders without reading or copying desktop files. Repeating setup preserves the folders. Status reports `git:false` and branch, worktree and Git operations remain unavailable. The account scratchpad is separate.

`getWorkspace` and `getWorkspaceChanges` include managed machine state and cloud worktrees. The server issues a new full workspace cursor when this view changes. Subscribe to `/api/events` for account-scoped `cloudProjectProgress` events with `projectId`, `stage` and `message`. A final empty message clears progress. A project checkout does not enable cloud model execution.

### Managed conversations

An account with `cloudThreads: true` can start a conversation in a project's checkout before its machine exists. For example, `{"name":"newThread","args":["p",null,"cloud"]}` selects the project's main checkout. A linked worktree ID can replace null. An omitted placement also selects the cloud. An explicit `"local"` placement is refused. A worktree that is on a desktop is replaced by the project's main cloud checkout. A subthread inherits the parent's placement. The server stores conversation history in the account workspace. The public thread, session and workspace views, sync rows and subsequent guest operations all use the chosen placement. The separate `serverTurns` capability still controls text-only model access.

An ordinary `openThread` leaves placement unchanged. To move a conversation from a desktop checkout, explicitly select a checkout in the same project.

```json
{"name":"openThread","args":["t"],"cloudCheckout":{"projectId":"p","worktreeId":null,"placement":"cloud"}}
```

This clears the desktop worktree association. It moves no files. A live writer lease, unfinished journal or archived thread blocks the change. A desktop can reclaim a thread by synchronizing its newer placement. A call that still names the old checkout then fails.

Send `{"name":"updateSettings","args":[{"featureFlags":{"cloud":false}}]}` separately from other settings. The server persists the opt-out before asking the provider to stop the account's project machines. It hides managed threads in the workspace, search and session views and refuses checkout use. A failed stop returns `CLOUD_STOP` and leaves access off. Retry the same call to retry the stop. Setting the flag to true restores visibility. A later guest operation wakes the selected machine. Neither setting creates or deletes a machine. Synced settings documents cannot change this permission.

### Managed checkout files and Git

An account with `cloudCheckout: true` can address a prepared project with a `cloudCheckout` field on the versioned `POST /api/call` envelope. Set `worktreeId` to null for the main checkout or to a linked cloud worktree ID from this project's workspace. A request naming a checkout never falls back to the server's own filesystem.

```json
{"name":"searchFiles","args":["","readme"],"cloudCheckout":{"placement":"cloud","projectId":"p","worktreeId":null}}
```

The service resolves the authenticated owner's saved lease and rechecks the provider labels, repository root, origin and commit on every request. A linked checkout also has to match its branch and common Git directory. Clients cannot specify a machine, owner, endpoint or guest root. A method whose first argument is already a cloud Place can omit the envelope selector. When both are present they must agree. Thread IDs require a matching synced cloud thread and the explicit selector. For file and Git requests made from a conversation, add `threadId` to `cloudCheckout`. The worker checks the thread’s current project, placement and worktree before contacting the provider. A different thread argument, archived thread, unfinished journal or live writer blocks a thread-scoped mutation. Use an unscoped checkout to claim a thread.

| Method | Behavior |
| --- | --- |
| `listDir`, `findFile`, `readFile` | The virtual root lists repository names. Paths use `repo/relative/path` or a relative name for a single repository. Reads accept regular files up to 1 MiB and return inert UTF-8 text, inline PNG, JPEG, GIF or WebP, or an unsupported-file result. |
| `saveFile` | Send `[path,newText,expectedText]` using the exact last read or `null` for a new file. UTF-8 text is limited to 1 MiB. The server replies with `{"saved":true}` on success or `{"saved":false,"text":"..."}` when the current file differs. A missing original or a refused write returns an error. |
| `saveFileAsset` | Send `[path,base64]` with a PNG, JPEG, GIF or WebP image up to 1 MiB. Use canonical standard base64 and a matching file extension. The guest creates missing parent folders and picks an unused name, adding a number on collision. The response contains `path` and `relative`. Existing files are never overwritten. |
| `warmFileSearch` | Returns `null` without contacting the machine. Werk warms only folders on its own computer. |
| `searchFiles` | Rank tracked and nonignored guest files. The account cache separates machine, commit, checkout, mount and directory. It refreshes after at most one minute or a managed mutation. |
| `searchCode` | Literal search with case and whole-word options. A request returns up to 200 rows. In a scratch folder select a directory containing at most 24 files. Regex and include or exclude expressions are unavailable. |
| `getGitState`, `getBranchLog` | Read the selected changes, pending commits, branch tips, comparison counts and up to 50 recent commits. This provider has no push credential. |
| `getFileDiff`, `getFileDiffs` | Compare working, staged or branch content. Batch requests take up to 12 paths. A supplied review head must still be current. |
| `getStagedChanges`, `getUnstagedChanges`, `stagePaths`, `unstagePaths` | Inspect the index or change exactly the selected paths. |
| `stageForAgent`, `commitChanges`, `commitStaged`, `discardChanges` | Use the authenticated guest checkout only. Writes require a single repository. Select both names of a rename. Discard removes selected untracked files. Pass `"unstaged"` to keep the index. |

Private names, parent traversal and unrecognized selectors fail closed. The server serializes guest operations with turns. Up to eight selected-file commits from the same session and project can wait behind a merge, sync or earlier selected commit. Their tickets expire after 210 seconds. The worker rechecks the waiting session, client connection, project, checkout and thread before executing. Other overlapping writes return HTTP 409. Refresh before retrying a conflict or a provider failure. A provider mutation may have completed before the connection failed.

### Provider API

`POST /api/cloud-provider` takes `{"op":"create","args":[{"labels":{},"size":"medium"}]}` or the same envelope for another operation. Creation returns an opaque handle. Supplied labels do not confer ownership. Direct machines are independent of project machines.

- `listMachines []` lists the caller's direct handles and the machines of removed projects. `start`, `stop` and `delete` take one handle. A removed project's machine accepts only `stop` and `delete`. `previewUrl` takes a handle and port.
- `readFile`, `readBytes`, `list` and `stat` take a handle and absolute guest path under `/home/daytona/workspace`. `readBytes` returns standard base64. `writeFile` also takes text. Each file is limited to 4 MiB. Reads verify the physical parent and require a regular file with one link. Writes publish a temporary upload in the checked directory. Private paths and Git internals are excluded.
- A missing file returns `code: "ENOENT"`. A missing stat returns `null`. A stat object contains `size` and `mtimeMs`, plus `dir` when the provider reports the type. Keep the saved machine when an individual file is missing.
- If the account reports `cloudDirectory: true`, `mkdir` takes a handle and absolute guest directory. It creates missing components with owner-only permissions and succeeds when an ordinary directory already exists. No command permission is needed.
- `exec` requires the separate operator flag. It takes a handle, guest command and optional `{cwd,timeoutMs,maxOutputBytes}`. The limits are 55 seconds and 1 MiB of combined output, returned as `stdout` with empty `stderr` and the guest `exitCode`. No caller-provided environment or alternate shell is accepted.

If the account reports `cloudExecStream: true`, use `POST /api/cloud-provider/exec-stream` with `{"id":"<direct handle>","command":"<guest command>","opts":{"timeoutMs":30000}}`. Only a direct machine created by the signed-in account is eligible. The service verifies ownership before starting the job. The same output and directory restrictions apply. The optional fields `shell` and `env` accept only `"sh"` and `{}` so a native client can send its defaults. The server supplies the shell itself and ignores the empty environment. The default timeout is 55 seconds. A zero timeout selects the streaming limit of 120 seconds.

Read one JSON object per line. A `chunk` frame contains new text in `data`. A `ping` frame needs no reply. A successful final `result` frame contains `value` with `exitCode`, `stdout`, `stderr` and `timedOut`. The final stdout includes the previous chunks. A timeout reports exit code 137. A provider failure ends with an `error` frame. Output only goes to the requesting socket. Closing the connection or revoking the session cancels the worker and requests cleanup of the guest job. After an interruption, check the machine before retrying. This route returns 404 while direct execution is disabled.

If the account reports `cloudTerminal: true`, `POST /api/cloud-provider/pty/open` starts an interactive login shell on a direct machine that the account created. Send `{"id":"<direct handle>","cwd":"/home/daytona/workspace","cols":100,"rows":30,"env":{"TERM":"xterm-256color"}}`. The folder must exist inside the workspace. `cols` goes up to 2000 and `rows` up to 1000. The optional `env` holds up to 64 plain names and 8 KiB of JSON, and reaches only that shell. Project machines have no terminals.

The reply stays open and carries one JSON object per line. The first is `{"type":"opened","ptyId":"..."}` or a final `error` frame. After that, `data` frames hold output, `ping` needs no reply, and `{"type":"exit","exitCode":5}` ends the stream. The exit code is -1 when the connection to the guest is lost, the machine is stopped or deleted, or cloud is switched off. Control the shell from other requests of the same account.

| Path under `/api/cloud-provider/pty` | Body | Behavior |
| --- | --- | --- |
| `/write` | `{"ptyId","data"}` | Sends keys. More than 1 MiB waiting for the guest returns 429. |
| `/resize` | `{"ptyId","cols","rows"}` | Applies the newest size. |
| `/kill` | `{"ptyId"}` | Ends the shell and its stream without an `exit` frame. Repeating it is safe. |

The first two return 404 for a shell that ended or belongs to another account. Closing the open request, signing out or stopping the server also ends the shell at the provider. An account can have 16 open terminals and the server 32. Each one holds one of the server's 64 sockets. Opening waits for the one provider slot, so it returns 409 during another cloud operation or turn. Keys, sizes and output do not wait. These routes return 501 while direct execution is disabled.

The disabled provider route returns 503 in account mode. Cloud operation failures use `{ok:false,error,code,status,sandboxError:true}` with a fixed diagnostic. HTTP framing, authentication, busy and rate errors use standard HTTP statuses. The per-account rate is 60 admitted operations per minute. Up to eight machines per account, eight sources per project and 32 worktrees per machine are supported. The worker requests cancellation on disconnect, revocation, shutdown or a 210-second deadline. An in-flight provider request can finish after cancellation. Mutating calls are never automatically replayed.

## OAuth, files and HTTP limits

The MCP routes need no session, because an authorization server reads the metadata and a code or refresh token is its own proof. `GET` and `HEAD /oauth/mcp/client-metadata.json` return OAuth client metadata. `POST /oauth/mcp/<provider>/token` accepts URL-encoded `authorization_code` grants with `code`, `code_verifier` and an allowed `redirect_uri`, or `refresh_token` grants with `refresh_token` and optional `scope`. An optional `resource` is forwarded. The server supplies the configured client ID and secret. It forwards only selected fields to a fixed endpoint. `POST /oauth/mcp/github/revoke` takes `access_token` and optionally `refresh_token` and returns 204 on confirmation. Each client has a limit of 30 provider requests per minute. The last entry of `X-Forwarded-For` names the client, and without it the direct address does. A form can have 4 KiB. The desktop callback is `http://127.0.0.1:33418/oauth/callback`. The host has no pending interactive MCP sign-in handler in this build, so `/oauth/mcp/callback` returns 404.

Token replies include an access token and available token type, scope, refresh token, identity token and lifetimes. Other fields and provider diagnostics are discarded. Treat successful replies as secrets. A failed provider grant may arrive as an OAuth error object on HTTP 200. Check for a grant before using it. Rate-limited responses include `Retry-After` in whole seconds. For Google sign-in, only an explicitly trusted proxy gets a separate rate window for each final numeric address. The MCP routes need no setting for this. The server tracks a maximum of 5,000 windows. Forwarded addresses are never used for authentication.

`GET` and `HEAD` serve files when `WEB_DIR` is set. When an HTTPS `PUBLIC_URL` is configured, web routes requested on another host redirect to that origin. When a proxy sends `X-Forwarded-Host`, its first entry is the requested host. It never changes the destination. API, health, preview and `/assets/` paths keep their own routing. Missing app routes fall back to `index.html` or `web.html`. Missing assets return 404. `/_preview/pending.attachments/<uuid>`, `/_preview/<thread-uuid>.attachments/<filename>` and `/_preview/<thread-uuid>.<preview-id>/<path>` serve staged files, allowed attachments and saved pages, with account-scoped blob fallback for saved content. Preview HTML has a sandbox CSP, loads only from `/_preview/` and starts with the reporter script. A request with `Sec-Fetch-Dest` of `iframe`, `frame` or `document` is redirected to `/_preview/~<ticket>/<host>/<path>`, which opens that preview host without a cookie for 12 hours. `/_preview/kit/` maps `mermaid.js`, `elk.js` and `inter.woff2` to locally supplied `WEB_DIR/kit/` or `DATA_DIR/kit/` files `mermaid.min.js`, `elk.bundled.js` and `inter-latin-wght-normal.woff2`, with the short names as fallbacks. Without them, the kit that the package contains answers. No kit library is downloaded at runtime. Static files are limited to 50 MiB and support single byte ranges.

Saved previews with a version 1 manifest resolve only files listed in it. The server checks each uncompressed SHA-256 and any declared size before serving bytes. Non-HTML assets support negotiated gzip. Ranges use uncompressed offsets. Verified non-HTML assets are cached as public and immutable for a year, include an ETag and support `If-None-Match` with HTTP 304 after authorization and verification. Responses vary by content encoding. HTML, staged media and attachments stay uncached.

The server accepts up to 64 concurrent sockets, a 16 KiB request head, a 128 MiB aggregate socket buffer budget and a 4 MiB pending queue per event stream. Ordinary requests and responses have a 30-second deadline. HTTP/1.1 requires `Host`. Repeated headers, ambiguous body lengths, chunk extensions and trailers are rejected. `Expect: 100-continue` is honored after header authorization. Request size limits also apply to chunked transfers.

| Request body | Wire limit | Gzip output limit |
| --- | --- | --- |
| `/api/call`, `/api/sync/blob` | 25 MiB | 25 MiB on calls. Raw blobs require identity encoding. |
| `/api/storage`, `/api/sync/meta` | 25 MiB | 128 MiB |
| `/api/cloud-provider` | 10 MiB | 32 MiB |
| `/api/cloud-provider/exec-stream`, `/api/cloud-provider/pty/write` | 2 MiB | 2 MiB |
| `/api/sync/threads` | 30 MiB | 256 MiB |
| `/api/sync/threads/fetch` | 1 MiB | 1 MiB |
| `/api/sync/blobs-batch` | 25 MiB | 64 MiB |
| `/api/snapshot` | 50 MiB | 50 MiB |
| `/oauth/mcp/*` | 4 KiB | Identity only |
| Other routes | 64 KiB | 64 KiB |

To receive compressed API JSON responses of at least 1 KiB, send `Accept-Encoding: gzip`. To send a compressed body, set `Content-Encoding: gzip`. Split large batches after a 413. Account storage quota failures return 507.

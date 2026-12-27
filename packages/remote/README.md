# Remote account and cloud client

This Blood package implements the 13 Werk account RPCs and 7 cloud RPCs. The only public functions are `remote.methods()` and `remote.call(name, args, root, cwd)`. The latter accepts a JSON array encoded as a string and returns a serialized `{"ok":true,"value":…}` or `{"ok":false,"error":"…"}`. Method names are case sensitive.

Supply an absolute, trusted, user-specific application state directory as `root` and the active project directory as `cwd`. The caller supplies `std.sys.Fs`, `std.sys.Env`, `std.sys.Clock`, `std.sys.Process`, `std.sys.Random`, `std.sys.Net` and `std.os.Libc`. The package depends on `bw` and `workspace`. It uses Blood's directory descriptor APIs and declares no custom externs.

## RPCs

| Method | Argument array | Result and effects |
| --- | --- | --- |
| `accountStatus` | `[]` | Local account status, optional progress and unexpected sign-out notice. May read the OS keyring. |
| `accountSetServerUrl` | `["https://host.example/team"]` | Save an HTTPS base URL. Sign out before changing the origin or path. |
| `accountSetAutoSync` | `[true]` or `[false]` | Save the preference. The client always reports `manualSyncOnly: true` and requires separate explicit sync calls. |
| `accountSignIn` | `[]` or `["https://host.example"]` | Browser sign-in with PKCE. Returns `pendingInitialSync: true` after saving a session. |
| `accountCancelSignIn` | `[]` | Signal the current interactive login to stop and return status. |
| `accountSignOut` | `[]` | Request server revocation and erase the OS keyring entry. Reports a warning if revocation could not be confirmed. |
| `accountDismissUnexpectedSignOut` | `[]` | Dismiss the notice without erasing a locked session. |
| `accountSyncUpload` | `[]` | Merge the portable workspace and eligible blobs into the chosen account. Enables this client's cloud RPCs after the server acknowledges metadata. |
| `accountSyncDownload` | `[]` | Merge remote projects and thread event logs and separately cache verified blobs. Returns status and a `syncResult` with merge counts and conflict IDs. |
| `accountCancelSync` | `[]` | Signal the active transfer to stop at a cancellation checkpoint. |
| `accountStorageUsage` | `[]` | Return `{"bytes":n}` for eligible local attachments, staged blobs and downloads across accounts. |
| `accountOptimizeStorage` | `[]` | Return before, after and saved bytes, migration and compression counts, removed asset count and elapsed milliseconds. |
| `syncGhToken` | `[]` | Explicitly read the local GitHub CLI token and send it to the connected host's `updateSettings` RPC. Returns `{"status":"synced"}` or `{"status":"missing"}`. |
| `cloudSecretCandidates` | `["project-id"]` | Local candidate paths, assignment counts, live-key hints and ignore flags. File contents stay local. |
| `setupCloud` | `["project-id",[".env.local"]]` | Ask the host to set up the project with these file names. Returns `null`. |
| `setCloudSecretFiles` | `["project-id",[]]` | Replace the selected file names on the host. Returns `null`. |
| `resetCloud` | `["project-id"]` | Ask the host to remove the project's machine and associated cloud worktrees. Returns `null`. |
| `cloudPreviewUrl` | `["project-id",8080]` | Request a validated HTTPS URL for port 1–65535. |
| `sendWorktreeToCloud` | `["project-id","worktree-id"]` | Request a worktree transfer on the connected host and return its validated `WorktreeResult`. |
| `openCloudWorktreeLocally` | `["project-id","worktree-id"]` | Request the reverse operation on that host and return its `WorktreeResult`. |

A caller can poll `accountStatus` or request cancellation from a second execution context. Other mutations use a nonblocking exclusive lock. Transfers run synchronously. Cancellation stops future work and cannot undo requests the server already committed. Repeat an explicit sync to resume from the latest manifest. There is no background transfer, sign-in upload, sign-out download, implicit GitHub credential submission or automatic retry after restarting the app.

## Connection and session security

The saved server URL takes precedence. Before first configuration the client checks `BLOODYWERK_ACCOUNT_SERVER`, `N8N_WERK_ACCOUNT_SERVER`, then `N8N_LOOP_ACCOUNT_SERVER`. The upstream default is `https://n8n-loop-804240560056.europe-west1.run.app`. Check the URL before signing in or sending data. Status and preference changes do not contact it.

- The system browser opens `/auth/start`. The client binds only `127.0.0.1` on an ephemeral port, validates a fresh state nonce and callback authority, and exchanges the code and verifier at `/auth/token`. The callback expires after three minutes. The bearer and verifier stay out of browser URLs and process arguments.
- HTTPS requests use `/usr/bin/curl` with system certificate verification, TLS 1.2 or later, a restricted environment, disabled user configuration, no redirects and bounded output and runtime. Headers and JSON travel on stdin. `/usr/bin/openssl` computes SHA-256 from stdin. Only the browser callback uses plaintext loopback HTTP.
- Interactive login requires macOS Keychain and `open`, or Linux Secret Service with `secret-tool` and `xdg-open`. Session credentials and account identity are stored together under a random OS vault entry and bound to the canonical server URL. An unavailable keyring fails closed. A protected endpoint's 401 must be confirmed by a second 401 from `/api/me` before removing the session.
- For the Blood server's protected browser routes, configure a trusted TLS reverse proxy to supply the server's dedicated login-only credential on `/auth/*`, including the token exchange. A direct operator bearer in a browser URL is unsupported. The desktop client does not configure the proxy.
- The `syncGhToken` RPC requires the initial upload and explicitly targets the selected server. Like Werk's forced sync action, each invocation sends the locally available token. A host must support protected credential storage for this action.

## Data boundaries and merge behavior

The account directory `<root>/remote` is private (0700). `account.json` records the URL, preferences, lifecycle state and opaque vault slot. `host-id` holds a stable generated host identifier. Progress, cancellation and temporary request bodies are scoped to an operation. Binary and compressed request bodies use exclusive 0600 files removed after the request or during cleanup on the next locked operation.

The client uses the version 1 sync endpoints under `/api/sync/` for `manifest`, `threads`, `threads/fetch`, `meta`, `blobs-batch` and `blob`.

- `workspace.snapshot` supplies portable projects, thread metadata and event logs. Account credentials, settings, arbitrary documents, queue entries and other host logs are excluded. Conversation text and attachments can still contain sensitive material. Review the selected account and local content before uploading.
- Merge skips destination threads with equal or higher event counts and respects destination tombstones. Before replacing a shorter log, the client checks its event prefix and preserves legacy host history when the local messages array is empty. This guards against known divergence. The upstream protocol has no conditional write for concurrent edits between the check and commit. Equal-length divergent histories are skipped by count.
- Downloads validate requested IDs, counts and metadata before `workspace.restore` merges under the workspace lock. Conflicting local threads are preserved. The local workspace uses events and does not reconstruct a separate model context from legacy history. Imported folders must be rebound locally. Downloading alone leaves a pending initial upload pending.
- Files come from `<root>/threads/<id>/attachments` for eligible threads and the explicitly staged `<root>/remote/blobs` tree. Staging accepts `threads`, `themes`, `skills`, `bots` and `preview-assets`. The client excludes links, legacy logs, browser caches, thumbnail caches and common credential filenames. This filter cannot identify every secret in arbitrary files.
- Downloads require exact length and SHA-256 and stay inert under `<root>/remote/downloads/<account-and-server-digest>`. The client never installs downloaded skills, opens downloaded paths or replaces active attachments. Signing out retains the isolated cache.
- Optimization acts only on staged files. It migrates legacy previews to content-addressed gzip assets, verifies compressed agent logs and turn patches before removing originals, updates turn indexes and removes unreferenced assets after a five-minute grace period. Invalid manifests prevent garbage collection.
- Limits include 20 MiB per thread, 256 MiB per workspace snapshot, 25 MiB per blob, 2 GiB of changed blobs per direction, 100,000 records or files per inventory, and 64 MiB per JSON response. Thread fetches start at 40 IDs and shrink on size errors. Small files below 256 KiB use batches targeting 2 MiB, with individual PUT fallback on a missing batch endpoint. Only idempotent sync requests have bounded retries.

## Cloud host requirements

The local candidate scan uses the project's first registered folder, three levels of subdirectories and up to 50 candidate files. It skips links, build directories and templates. A local Git repository can use the system Git `check-ignore` query. No secret file contents are sent by setup.

The other cloud methods call the selected host's version 2 `/api/call` endpoint with the account bearer. The host must implement the operations and have access to its own project checkouts and cloud provider. A cloud-only host can reject desktop worktree moves and file selection. The Blood account server alone does not provision Daytona machines. This client does not run provider setup scripts, launch a sandbox browser, make Git changes on the calling computer or switch the whole application to a remote execution host. `cloudActive` means that this account completed its initial upload and is eligible for authenticated remote operations. Remote failures are returned as errors.

## Source mapping and verification

The implementation follows Werk's desktop `account.ts`, `account/` and `ipc/account-handlers.ts`, host `data/sync.ts`, `cloud/` and `handlers/cloud-handlers.ts`, and protocol `host-api/ipc.ts`. Provider execution remains on the host side. The client exposes polling in place of the Electron event bus.

From the repository root, use the isolated wrapper with Blood 0.0.25.

```sh
EXTRA_PKGS="workspace gitops" .local/verify remote check remote
EXTRA_PKGS="workspace gitops" .local/verify remote lint remote
BLOOD_NO_VERDICT_CACHE=1 EXTRA_PKGS="workspace gitops" .local/verify remote test remote
```

The tests use fresh workspace roots, synthetic accounts, a process-local vault and scripted responses. They exercise a real loopback PKCE callback, system digest subprocesses, gzip transfers, error handling and cross-root workspace merges. When OpenSSL 3 is installed in a supported system path, a disposable HTTPS listener verifies curl's local CA acceptance and default rejection. The tests never use a live account, browser, Keychain entry, GitHub credential, Git operation or cloud provider.

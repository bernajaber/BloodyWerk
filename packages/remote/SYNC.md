# Desktop background sync

## Start, pause and resume

Open **Account** on macOS or Linux. Check the server address and signed-in account, select **Background sync**, review the transfer and choose **Turn on sync**. This authorizes two-way sync for the whole local profile. Use a separate profile for each account if their work must stay separate. Switching accounts keeps the existing local conversations and settings. Enabling another account shares those local records with the new destination.

Closing the app stops the worker. The saved grant lets the desktop resume when reopened. Switching off background sync or choosing **Stop background sync** clears the grant. Signing out also detaches sync before requesting server revocation. Changes already committed on either side remain. A manual upload or download does not grant continuing access. The GitHub token action always needs separate consent.

The native account server requires a configured HTTPS endpoint, valid signed-in session and working OS keyring. See [connection requirements](README.md#connection-and-session-security). Review the local data before uploading. Free text, attachments, themes and learned Skills can contain sensitive information.

For direct reads and explicit record changes in a trusted native host, see [signed-in account storage](STORAGE.md).

## Data shared with this account

| Data | Behavior |
| --- | --- |
| Projects and conversations | Sync portable project names, sources, groups, thread summaries and validated public events. Local paths are removed from source and attachment records. Folder sources on a new device require local binding. An existing local project's name and icon can change without replacing its local bindings. |
| Preferences | Only theme names, voice display preferences, prompt suggestions and the board, projects and todos display flags enter the local sync adapter. The time that the person chose for deleting archived conversations, also "Never", goes to the account. It is not sent if the person never chose one. Each choice is sent, also of the same time again, as in Werk. A time from the account does not change this computer. At the first contact, and for a time that an earlier version saved, the account keeps the time that it already has. This computer can then show another time than the account until the person chooses one here. Other model settings, execution permissions, credentials, keyring entries and machine identifiers stay local. |
| Tasks | Share local todo fields and checklist items. External task providers and task-to-project or thread links stay local. Only bot appearance and name are shared. New bot profiles are muted, read-only and have no jobs, triggers or routines. |
| Files | Include eligible thread attachments, native theme JSON and CSS, learned Skill descriptions and explicitly staged blobs under the account client's `blobs/` directory. Executable integrations, account control files, project checkouts, global Skills, browser caches and local preview snapshots are outside the inventory. |
| Downloads | Verify each blob before storing it under `<root>/remote/downloads/<server-and-account-digest>/`. Keep concurrent file versions in separate `.cloud-conflict` copies. The cache is inert and excluded from future uploads. A downloaded Skill, theme or attachment is never installed automatically. |

The native server advertises SHA-256 and size. Background sync also accepts an older Werk Google Cloud Storage listing that supplies only an MD5 transport checksum and size. A local file with the same size and checksum counts as the same file and is not transferred. A file that differs or is absent locally is downloaded over authenticated HTTPS, verified against that checksum and cached with a local SHA-256. An object without a checksum is downloaded once per listing to calculate its SHA-256. A supplied SHA-256 always takes precedence. Size alone is insufficient. Manual transfers follow the same rules. Whole thread histories in an old listing are left out, because threads travel on their own route.

A server can store other passive version 1 data from compatible peers. For example, collection documents such as `mcp/servers.json` merge by ID or key and the newer `updatedAt`. The native desktop does not activate or export an arbitrary server definition, automation, credential or application document. Conversation events are projected through the workspace's portable serializer. The client preserves existing legacy model context on a matching cloud revision without installing it in the local runtime.

## Reading saved previews

The desktop checks the local snapshot first. On macOS and Linux, a missing snapshot can use the current background sync authorization only for a registered, retained thread in the same account’s completed sync checkpoint. The reader verifies cached bytes by SHA-256, including legacy folders and older manifests that omit an asset size. If needed, it requests the page under `/_preview/` on the configured server without redirects. The session and grant are checked again before the response is released. A failed or stale lookup returns no page and leaves the account signed in.

The local `preview-assets` directory can contain files from unrelated projects. Background sync excludes that directory. An application can still explicitly stage eligible files under `remote/blobs`. See the [cloud preview integration](README.md#cloud-preview-integration) for the sandbox publication boundary.

## Operation and recovery

The desktop supervises one private `werk --account-sync` worker per active profile across windows. The child receives a restricted environment and watches an open stdin pipe for owner exit. It accepts no request arguments. There is no matching RPC. The CLI delegates the fixed mode to `host.account_sync`, which supplies the typed settings and task adapters to `remote.account_sync`. Smoke and snapshot modes skip the supervisor.

The worker requires an unlocked account session and a separate OS vault grant matching the session, server, account and resolved profile. Legacy settings and signed-out preferences cannot create this grant. A pre-engine login that never completed sync requires a fresh sign-in. A 401 only clears the session after a second rejection from `/api/me`. Unconfirmed rejections, a locked vault and failed storage checks keep local work intact.

1. The worker subscribes to `/api/sync/events` and compares portable metadata, thread revisions, tombstones and the file manifest. It falls back to `/api/events` on a missing stream route and refreshes periodically if both streams are unavailable. Each worker uses a random origin to suppress its own notifications.
2. On a quiet computer the worker checks file identity at native workspace, settings and task commit points every 350 ms. It debounces local changes for 2.5 seconds. A 30-second inventory checks native file changes without rehashing or transmitting unchanged files. Closely spaced server notices coalesce over 200 ms. A single known thread change fetches just that history.
3. Each pass takes the same lock as a manual transfer. Reads and compare-and-swap commits use short native store locks. Busy threads, concurrent edits and active approvals are deferred. An explicit purge marker suppresses older copies of a removed thread and skips its attachments, previews and sidecars. Fetching new events for a known thread preserves any unsent local title, pin or archive change.
4. Metadata and thread deltas use gzip. Thread reads start at 25 IDs and shrink on oversized replies. Uploads target 2 MiB chunks. The worker serializes bounded requests and checkpoints confirmed progress. For a peer that replies only with `{"ok":true}`, the worker reads back metadata and checks new logs against the next manifest. Those logs remain provisional until the worker compares their events. An equal event count cannot authorize a rewrite. Small blob batches fall back to individual PUTs on a missing batch endpoint. Limits are 20 MiB per native thread and 25 MiB per file.
5. An edited or rewound thread sends its last confirmed event count. The Blood server also compares the prior version. On a concurrent change, the worker preserves the other history as a deterministic **(cloud conflict)** thread, records the pending original and retries from its saved base. A restart reuses that copy. Peers without version support cannot guard against every same-length race.
6. Transient failures retain unacknowledged changes and retry after 15, 30 and then 60 seconds. The next attempt reloads durable state. The desktop rereads changed local data after commits and waits for active edits to finish. A missed notification sequence triggers a complete view refresh.

The private directory `<root>/remote/sync/<server-and-account-digest>/` contains `checkpoint.json` and `sync-pending-conflicts.json`. They store public IDs, revisions, sizes, timestamps and fingerprints, with no conversation bodies or session tokens. A malformed checkpoint blocks automatic use. An earlier version refuses a checkpoint with the field `retention_choice` or `retention_time` and changes nothing in it. Preserve both the workspace and this directory when investigating conflicts. Local progress and invalidations are published separately in the private account directory.

Archive cleanup has its own opt-in. During a transfer the operation lock blocks cleanup. A background worker between transfers keeps only its owner lock, which allows a sweep to run. A local deletion retires the matching transfer checkpoint and pending conflict entry on the next pass. It leaves the copy on the other device intact. The local tombstone blocks older and equal revisions for 90 days. A strictly newer remote edit can recover that conversation through incremental sync. Manual snapshot imports keep the tombstone until it expires.

## Local status and controls

`accountStatus []` reports `supportsBackgroundSync`, `autoSync`, `manualSyncOnly` and a display-only `connectionTag` when signed in. An active grant adds `syncState` (`idle`, `syncing`, `offline` or `error`) and optional `syncError`, `syncRetryAt`, `lastSyncAt`, `pendingConflicts` and `syncProgress`. Progress includes stage, direction, completed and total units, bytes, already-synced counts and a bounded `syncingThreadIds` list. The desktop uses `accountSetAutoSync [true, connectionTag]` to check that the confirmed login is still current under the account lock. Use `[false]` to pause. `accountCancelSync []` targets a running manual transfer first. Otherwise it stops background sync.

The first successful background reconciliation or explicit manual upload ends the pending initial sync state. Signing in alone does not authorize background transfers. The [server API](../../apps/server/API.md#portable-account-sync) details acknowledgements, version checks and host event delivery.

## Implementation and tests

The upstream references are Werk's `packages/host/src/data/cloud-sync-engine.ts`, `sync.ts`, `remote-sync-watcher.ts`, `packages/host/test/cloud-sync-engine.test.ts` and `apps/desktop/src/main/account.ts`. The native implementation uses local opt-in, a separate worker and serialized transfers. It does not inherit automatic sync or credential submission from an older client.

The tests use disposable profiles, a synthetic vault, a stateful peer, loopback fixtures and isolated native host stores. They cover two-device sync, live progress and invalidation, account migration and cancellation, equal-length edits and rewinds, crash recovery, retries, file integrity and the boundary between passive data and native capabilities.

To exercise desktop sync against a packaged loopback server, build `server.main` and set `BLOODYWERK_SERVER_TEST_BIN` to the absolute executable path during the native `packages/remote/packaged_sync_tests.blood` run. It starts a disposable server in local sign-in mode. The fixture supplies an in-memory vault and a private test proxy. PKCE, account RPCs, interrupted upload and resume, host reads, verified binary downloads, opt-in background changes and per-session revocation use the native client paths. No live gateway, provider, OS keychain or browser is required.

Both manual and background transfers reject the current bearer and local account slot or sync grant in outbound JSON, paths and binary payloads. The same checks apply before storing downloaded data. This check supplements the portable-file allowlist. Review project data for unrelated secrets before syncing.

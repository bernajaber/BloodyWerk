# Native platform services

`platform.methods()` lists the supported RPC names. `platform.call(name, args, root, cwd)` takes a JSON argument array as text and returns a JSON envelope with either `ok: true, value` or `ok: false, error`. The host supplies the standard Blood filesystem, environment, process, clock, network and random services. The package uses the workspace packages `bw`, `settings`, `protocol`, `connectors` and a [small local subset of Blood’s Objective-C block support](../../notices/objc/README.md).

The port implements all 33 upstream invocation names in the six assigned groups, plus `pickFolders` and `wslDistros`. Local methods also support confirmation, browser layout, page previews, power management, shared CLI installation and reviewed release requests. Native windows consume worker replies instead of Electron renderer events.

## Desktop controls

Open **Settings → System** on macOS or Linux. Each change has a review step.

- In **Updates**, check GitHub and review the release notes. The extracted Linux package downloads a new version on its own and installs it when you choose **Restart**. See [Self-update](#self-update). Every other copy offers **Open release page** or **Open when idle**. You can cancel a waiting request here.
- In **Power & access**, choose **Off**, **While agents work** or **Always**. The display choice is separate. Waiting for approval allows sleep in agent mode.
- In **Terminal**, review the command path and any earlier executable on PATH. Personal installation is the default. **Shared on Mac** checks the Applications bundle and affects every user of the Mac.

## Host integration

- Link the package using `Dep { name: "platform", allow_ffi: true }`. This package confines its platform-specific FFI to a macOS microphone helper with separate authorization and opt-in listening modes. The entry point `platform.microphone.main` builds a separate executable. On macOS, build with `blood build platform.microphone.main -o bloodywerk-mic`, then package and sign it beside `werk`. Leave it out on Linux. The main RPC path does not need raw framework authority.
- On macOS arm64, build `blood build webpanel.main -o bloodywerk-webpanel` and package and sign the helper beside `werk`. The separate [webpanel package](../webpanel/README.md) owns the WebKit FFI. The desktop can send Stop or Close concurrently with a pending navigation.
- Keep all browser methods and `platform*` calls local. The worker calls `werk rpc platformHoldAwake '[]'` with a single-use lease identifier in a minimal environment. Route it to this package using the same `BLOODYWERK_HOME`. It must be able to run concurrently with the initiating RPC.
- Use the original app root for development-profile management. After a selection change, the host can reopen its stores using the `path` from `devData`. The UI can read `appearance` from the same result. This package cannot restart other host processes or modify another package’s open stores.
- After selecting a profile, read `keepAwake`. Call `setKeepAwake` with `[{}]` to reapply an inactive saved Always preference. Pass `platformRunningWork` an upstream `RunningWork` snapshot on changes and at least once per minute during active turns. Send `[null]` when the source becomes unavailable. Agent mode needs fresh reports. Call `platformReleaseAwake` at shutdown.
- While `updateState.manualRequest.status` is `waiting`, send fresh work reports every two seconds, including when idle. Only a work report can advance a deferred request. Show **Open release page** and **Cancel** in the desktop UI. An `opened` status acknowledges the browser handoff. The app cannot determine whether a package was verified or installed.
- Update the `VERSION` constant in `update.blood` alongside the CLI and desktop versions for releases. The current version is `0.1.0`.

Local state lives under `<root>/platform`. Paths supplied by RPC clients cannot choose an installation target, executable, reset directory or process to terminate. Browser addresses follow the navigation policy below. Data files are replaced atomically, and state transitions that need read-modify-write use sibling locks. An existing symlink in place of a managed directory is rejected.

## System and development data

| Method | Arguments | Behavior |
| --- | --- | --- |
| `pickFolders` | `[]` or `[absoluteInitialDirectory]` | Opens a multiple-folder chooser and returns an array of canonical directory paths. Cancellation returns `[]`. |
| `wslDistros` | `[]` | On Windows, the package returns WSL 2 entries as `{name,default,rootPath}`. Other systems and an unavailable WSL service return `[]`. |
| `cliInstallStatus` | `[]` | Reports `missing`, `installed`, `other` or `unavailable`. Installed status includes `managed`, `onPath` and an optional `shadowedBy` from the host’s current PATH. |
| `installCli` | `[false]` or `[true]` | Installs a symlink at `~/.local/bin/werk` on macOS or Linux. Only `true` permits replacing an existing symlink. Regular files and directories stay in place. |
| `platformSharedCli` | `[]` or `[false]` | Checks or installs the optional macOS link at `/usr/local/bin/werk`. This call cannot replace an existing command. |
| `uninstallCli` | `[]` | Asks the user before removing a link to the current launcher. |
| `fullDiskAccessStatus` | `[]` | Opens and closes the macOS TCC database without reading it. Returns false on other platforms or when the probe fails. |
| `openFullDiskAccessSettings` | `[]` | Opens the macOS Full Disk Access panel. |
| `keepAwake` | `[]` | Reads `{mode, keepDisplay, active}`. Only a live, acknowledged lease counts as active. |
| `setKeepAwake` | `["off"]`, `["agents"]`, `["always"]` or `[{"mode":"agents","keepDisplay":true}]` | Accepts partial updates, including `[{}]`. Starts or releases the system inhibitor when needed. |
| `platformRunningWork` | `[{"agents":[{"threadId":"t","title":"Build","waiting":false}],"commands":0,"queued":0}]` or `[null]` | Supplies host activity. Reports expire after two minutes. Only active agent threads count for agent mode. |
| `platformHoldAwake` | `[]` | Internal worker restricted to a matching random lease. Waits under the native inhibitor until the owner exits or the lease changes or expires. |
| `platformReleaseAwake` | `[]` | Releases only the calling owner's lease and preserves saved preferences. |
| `devData` | `[]` | Returns `active`, `onStable`, `stablePath`, `path`, `profiles` and `appearance`. Each profile includes an id, name, creation time, thread entry count and a `hasWorktrees` flag. A clean checkout still blocks reset. |
| `devDataUse` | `["fresh"]`, `["clone-stable"]`, `[id]` or `[null]` | Creates or selects a managed folder or returns to the original data directory. A live takeover of another installation is unsupported. |
| `devDataDelete` | `[id]` | Asks the user before archiving an inactive, recognized profile in `platform/discarded`. It can be recovered manually. |
| `devDataReveal` | `[]` | Opens the selected directory in the system file manager. |
| `devAppearance` | `["light"]`, `["dark"]` or `["system"]` | Persists the requested theme for the desktop consumer. |
| `factoryResetWorktrees` | `[]` | Lists changed or unverified worktrees. For ordinary linked Git checkouts inside the same private profile, a bounded read of the index, loose HEAD commit and files supplies the branch and changed-file count. Unverified or unsupported checkouts return `files: null`. No repository commands run. |
| `factoryReset` | `[]` | Asks the user before moving the active development profile’s data into a private recovery folder in `platform/discarded`. Locks and reset bookkeeping stay in place. The host refuses a locked profile or any remaining worktrees. A general app or user-home wipe is unavailable. |
| `takeFactoryReset` | `[]` | Consumes the selected profile’s reset marker once. |
| `platformConfirm` | `["replaceCli",review,true]`, `["uninstallCli",true]`, `["uninstallCli","applications",true]`, `["devDataDelete",id,true]` or `["factoryReset",activeProfileId,"RESET"]` | Explicit local confirmation after consent. For replacement, `review` supplies `shared` and exactly one nonempty value for `target` or `fileStamp`. |

The upstream uninstall, profile removal and reset calls use a native prompt with Cancel selected by default. macOS uses a fixed dialog script through `/usr/bin/osascript`, with the label passed as one data argument. Linux uses `/usr/bin/zenity` in plain text mode. A missing panel, cancellation or timeout fails closed. A local CLI without a desktop can use `platformConfirm`. No approval is stored for later actions.

On Windows, sleep prevention, confirmations and the folder dialog each run one fixed script in the PowerShell of the system. The lease worker holds the sleep request through a child that ends with it. Profiles and manual update requests work as on the other systems. The managed `werk` link reports `not-mac`, as in Werk. Folder selection uses a fixed macOS `choose folder` dialog, Linux Zenity or the Windows Explorer dialog. Windows starts its own PowerShell with a fixed script. The start folder and the separator reach it in environment variables, never in the script. The start folder can be a WSL folder such as `\\wsl.localhost\Ubuntu\home`. A start folder that is absent falls back to the home folder. The optional starting directory defaults to the local home folder. The caller cannot preselect an answer. The picker accepts at most 256 distinct directories, rejects control characters, and reports an unavailable dialog as an error. WSL discovery uses only the system `wsl.exe -l -v`, with a five-second timeout and UTF-8 or UTF-16LE decoding. It excludes Docker Desktop distributions and WSL 1. It never starts a distribution. Git in a WSL folder runs in `packages/gitops`.

Personal installation uses the packaged `werk` or an absolute `BLOODYWERK_CLI` ending in `/werk`. The shared macOS location accepts only the running bundle's launcher under `/Applications`. The launcher must be an executable regular file without group or other write access. Shared installation can create missing directories if writable. For a protected location, macOS shows its own administrator password prompt. Then one fixed script makes, replaces or removes the link. BloodyWerk does not receive the password. If the user cancels the prompt, nothing changes. A replaced file stays beside the link as `werk.before-bloodywerk`. Only the last replaced file is kept. Neither option edits shell profiles or PATH.

Replacement requires filesystem support for atomic exchange. Symlink replacement and removal verify the previous link’s target and file identity in a private staging directory before deleting it. A reviewed, single-link regular file in the shared location moves to `werk.before-bloodywerk` and stays there after uninstall. The file takes the place of an older backup only after the exchange succeeds. A changed file, or a directory at either path, prevents replacement. If a concurrent writer displaces another entry, the error reports its recovery path.

`awake.json` saves only the mode and display choice. The worker stores lease and activity data separately in `awake-session.json`. A legacy combined file remains readable. macOS uses `/usr/bin/caffeinate` for idle sleep and optional display sleep. A separate best-effort AC assertion persists across live display changes. The worker checks for an early helper exit without dropping the idle blocker. It reaps the helper when the lease ends. The helper also watches the worker PID in case the worker crashes. Linux uses `/usr/bin/systemd-inhibit` with sleep and optional idle inhibition. Display handling depends on the desktop environment. Missing primary utilities and failed starts return errors. The parent process owns the lease. The worker checks the on-disk token twice a second and checks process liveness using signal zero only.

A clone copies the same entries as Werk: workspace, settings, threads, memory, usage, bots, routines, skills, canvas themes, questioners, caches of models and usage, the host ID, `auth.json` and the database. It does not copy locks, other caches, worktrees or a database that was set aside. These files can contain private data. On macOS, `cp -cR` makes an APFS clone. On a different volume or system, the files are copied. A link in the source profile stays a link in the copy, so both profiles use the same files. A data folder of the original Werk, Loop or Rokura can be the source only if its entries are not links. The database is the `database` folder of Werk. The store of BloodyWerk in `hoststore-<id>` is not copied. If the source has no such entries, the new profile is empty. Reset and archival refuse a profile with a host lock, repositories, workspaces, worktrees or a top-level Git checkout. Close other users of a profile first.

## Browser and link cards

| Method | Arguments | Behavior |
| --- | --- | --- |
| `browserTabs`, `browserOpen`, `browserClose` | `[]`, `[threadId]`, `[tabId]` | List, create or close thread-owned tabs. Closing discards the tab's history. |
| `browserNavigate` | `[tabId,input,options?]` | Loads a normalized HTTP(S) address or a DuckDuckGo query. Set `loopbackOnly:true` in the options to require a loopback destination at every redirect. |
| `browserGo` | `[tabId,"back" or "forward" or "reload" or "stop"]` | Loads a history entry, reloads the current document or cancels a pending transfer. |
| `browserThumb` | `[tabId]` | Returns a 640-pixel-wide JPEG data URL from a hidden WKWebView, or `null` for a blank, displayed, closed or uncapturable tab. |
| `browserLaunch` | `[tabId,true]` | Explicitly opens a public address using the system browser. Supply the confirmation only after a direct user gesture. |
| `browserSetCurrent`, `browserSetBounds` | `[tabId]`, `[tabId,{x,y,width,height} or null]` | Selects a tab or places its dedicated WebKit window in screen points. Null or empty bounds hide the window. |
| `platformBrowserLayout` | `[]` | Returns `{current,tabs:[{id,bounds}]}`. |
| `platformPagePreview` | `[html]` | Renders up to 1 MiB of inline project HTML to a 1280 × 800 JPEG data URL in an isolated one-shot helper. No network, linked files, scripts or project path are available. |
| `linkPreview` | `[httpsUrl]` | Returns the upstream `ok`, `unsupported`, `not-found` or `error` result for a supported item. A connected app's failure adds its reason in `error`, on one line and with configured secrets redacted. |

The macOS helper renders passive HTML, inline styles and SVG with a nonpersistent WebKit data store. Browser pages may also include bounded same-origin stylesheets and raster images. Only a user navigation, history action or page link can start an anonymous GET. Redirects cannot switch between public and loopback addresses or downgrade HTTPS. Public connections require globally routable addresses on ports 80 or 443. Local requests permit only `localhost`, `127.0.0.1` and `[::1]`. The helper refuses external launch of local pages. Embedded credentials and common authentication and signature parameters are refused. Avoid sensitive queries and paths.

Successful navigation returns the actual page title, current URL, loading status and history flags. A redirect or failure sets a transient `redirected` or `loadFailed` flag. After 30 seconds a pending navigation returns `loading: true` while work continues. Read `browserTabs` to refresh after a delayed result or a link click. Stop returns the last committed page. Closing a tab rejects any pending load with `loadFailed`. The helper keeps up to 100 tabs with 100 history entries each in memory, with a 16 MiB aggregate document and address limit. Closing the last tab or quitting the owning desktop or shell ends the session. See [webpanel](../webpanel/README.md) for build instructions, testing, limits and isolation.

On systems without the helper, the existing address-only fallback stores up to 8 MiB of navigation history on disk. Tab titles show host names, bounds and focus are metadata, and moving through history does not start a load. Reload asks before reopening an address externally. A local caller may also request `openExternal:true` during navigation after a user gesture. The fallback refuses external launch of loopback-only entries. Loaded-page thumbnails, Stop and static previews return explicit unsupported errors. The host cannot observe the result of a system-browser launch.

Choose **Preview Link** on a supported transcript link to make a request. GitHub can read an explicitly configured `BLOODYWERK_GITHUB_TOKEN` or use anonymous access when `BLOODYWERK_PUBLIC_PREVIEWS=1`. Linear can use `BLOODYWERK_LINEAR_KEY`. Direct lookups send validated identifiers to fixed API endpoints. A Linear result must match the original workspace and issue key when the service supplies a URL. Preview requests never invoke the GitHub CLI or trigger sign-in.

If direct access is unavailable or fails, the host can use an enabled, trusted MCP connection with a read grant for the corresponding tool. Linear uses `get_issue`, GitHub uses `issue_read` or `pull_request_read`, and Plain uses `get_thread`, `getThread` or `thread`. Connector discovery, reads and API retries share a 15-second deadline. The desktop coalesces identical reads and keeps up to 200 successful or missing results in memory for five minutes, scoped to the workspace and observed connection. Failures can be retried immediately.

## Voice and releases

| Method | Arguments | Behavior |
| --- | --- | --- |
| `voiceMicStatus` | `[]` | Reports AVFoundation authorization for the macOS probe’s responsible process. Without a supported probe the result is `unknown`. |
| `voiceRequestMicPermission` | `[]` | Opens macOS or GNOME microphone privacy settings if permission is unresolved and checks again. No access is assumed. |
| `voiceRealtimeConnect` | `[{"sdp":"…","model":"…","voice":"marin","outputModalities":["audio"]}]` | Exchanges an OpenAI WebRTC offer for `{sdp,model}`. Only `sdp` is required. Default model selection falls back on provider model-unavailable responses. |
| `voiceRealtimeSession` | `[{"provider":"google" or "xai","model":"…"}]` | Returns a WebSocket URL with a short-lived Gemini token or a separate xAI subprotocol. Model is optional. |
| `updateState`, `updateCheck` | `[]` | Reads the cached release state or explicitly checks the public `bernajaber/BloodyWerk` release list. |
| `updateInstall` | `[]`, `["now"]`, `["idle"]` or `[when,queuedCount,source]` | A copy that replaces itself installs the ready package now or when work is quiet. Other copies open the checked newer release in the default browser. Optional source is `navbar`, `notice` or `settings`. |
| `updateCancelRestart` | `[]` | Cancels a waiting manual update. Repeated cancellation is safe. An already opened page stays open. |
| `platformStageUpdate`, `platformFinishUpdate` | `[]`, `[ticket]` | Internal workers of [Self-update](#self-update). The first stores the checked package. The second needs a random one-use ticket and swaps the folders after the desktop closes. |
| `updateRunningWork` | `[]` | Combines a fresh window report and a bounded projection of the current workspace index, or returns `null` for unknown activity. |
| `platformReleaseAction` | `[action,review]` | The desktop submits `now`, `idle` or `cancel` with the reviewed version, check timestamp, request timestamp, generation, status, queue count and window activity. Rejects stale decisions. |

Enable `featureFlags.voiceControl` in Settings to use the settings package’s provider resolver for OpenAI, Google or xAI. Only API keys bound to the provider’s official endpoint are eligible. Subscription and custom endpoint credentials are rejected. For an environment-only setup, set `BLOODYWERK_VOICE=1` and `OPENAI_API_KEY`, `GEMINI_API_KEY` or `XAI_API_KEY`. Setting `BLOODYWERK_VOICE=0` disables signalling even if the preference is enabled. RPC callers must protect the short-lived session result and supply their own consent and media handling. The macOS desktop uses [the dedicated voice helper](../../docs/voice.md) for opt-in on-device dictation, provider WebSockets, playback and draft suggestions. The permission method opens settings and does not start recording, trigger a first-use consent dialog or register a global shortcut.

HTTPS requests use the system curl executable with system TLS, an empty credential environment, no redirects, a 15-second transfer timeout, a 2 MiB response cap and private stdin for request data. The Windows link preview uses `C:\Windows\System32\curl.exe`. The macOS and Linux clients use `/usr/bin/curl`. A manual release is reported as `status:"idle"` with `manual:true`, `next` and a fixed GitHub `releaseUrl`. The five highest stable semantic versions among the ten returned releases are kept.

In a copy that does not replace itself, only an explicit request can open a release page. The successful check must identify a newer published stable tag. Missing publication flags allow informational notes only. The desktop counts published entries in the returned list, shows a lower bound when the installed version is missing, and identifies a listed macOS package only alongside its published checksum file. The user chooses and verifies the package. That copy downloads, executes and installs nothing and schedules no restart. Reading state or checking releases never opens a page.

A `now` request waits if more messages are queued than the caller acknowledged. An `idle` request can proceed immediately on the first fresh idle observation. Otherwise it needs ten continuous seconds of idle reports. Active or waiting turns, queued messages and unknown activity reset that interval. Background commands do not block it. The request expires after one hour. A changed release or opener failure produces an error. The additional `manualRequest` state records `waiting`, `opening`, `opened`, `canceled`, `expired` or `error`. If the host crashes during a handoff, an unresolved `opening` becomes an error after two minutes. Trying again requires fresh confirmation.

The updater tests run offline. They exercise staged replacement, error reporting, restart decisions, AppImage exchange and the folder swap with inert files in temporary directories. Production never grants elevation, sends updater telemetry or accepts a custom feed. The [desktop platform pair map](../../parity/pairs/desktop-platform.tsv) distinguishes equivalent behavior from partial coverage. Guarded and generated upstream declarations have additional native tests outside the literal pair map.

## Self-update

The extracted Linux package replaces itself like Werk's AppImage does. A source checkout, a macOS build and any folder with other entries beside the package keep the manual release page. The macOS app needs a Developer ID signature first. Without one, nothing can prove that a new bundle comes from the same publisher.

1. The desktop checks GitHub 15 seconds after it starts, every 30 minutes and when **Updates** opens. A newer release needs `BloodyWerk-linux-<arch>.tar.gz` and its `.sha256` file, both complete on the same tag.
2. A detached worker downloads the package to `platform/updates`. The desktop shows the progress. The package stays ready after a restart or a failed newer transfer.
3. Nothing is unpacked or installed before the person chooses **Restart** or **Restart when done**. The second waits for the same ten quiet seconds as a manual request, without the one-hour limit. **Cancel** stops it. Unsent or unsaved text in the window needs its own answer, and holds a waiting restart. The answer covers only the text that was there. Text typed later asks again, also while the host unpacks.
4. The host hashes the package again and unpacks it into a private folder beside the app. It checks the layout, then hands a one-use ticket to a second worker. The files reach the disk first. The desktop closes, the worker exchanges the two folders atomically and opens the app. Running turns [continue](../host/restart_resume.blood) after the restart.
5. The old folder stays beside the app as `.bloodywerk-update-<id>` until the new copy answers its first update call. If the new copy closes before that, the worker puts the old one back.

| Risk | Control |
| --- | --- |
| Another origin | Fixed addresses for the release list and the files. One redirect at a time, only to GitHub's two file storage hosts, only over HTTPS. No RPC argument, setting, environment variable or release note selects an address. |
| Changed or partial file | The published SHA-256, GitHub's own digest when it lists one, and the published size must all match. The host repeats the check before it unpacks. |
| Older version | Only a higher stable version than the running one. |
| Unexpected contents | One folder with the desktop and the `werk` program. A later version may add files. Regular files only, no links, no special permission bits and no files that others can write. |
| Wrong target | Only the folder that contains the running `werk`, and only for a request from the desktop inside it. Other copies that share the data folder ignore that request. |
| Programs that still run | A second window, a server or background work from the same folder stops the update with a message, before the window closes and again before the swap. Terminals keep working on their open file. |
| Failure during the swap | An atomic exchange. If the new copy does not open or closes while it opens, the worker restores and opens the old one. If the desktop stays open for a minute, nothing changes. The worker never signals a process. |
| Files of the person | If the old folder holds a file that the new package lacks, it stays beside the app as `<name>-<version>`. |

The checksum and the package come from the same release, as in Werk's Linux build. They detect damage and a replaced file in storage. They do not protect against someone who can publish releases in the repository. A publisher signature would.

## Source and verification

The upstream references are Werk’s desktop `electron-env.ts`, `cli-install.ts`, `full-disk-access.ts`, `keep-awake.ts`, `dev-data.ts`, `factory-reset.ts`, `browser.ts`, `updater.ts` and `voice.ts`, the host’s project handlers, `wsl.ts`, browser scripts, link-preview resolvers and voice handlers, and the protocol’s IPC and link-preview definitions. Fixture tests adapt examples from the desktop and host suites. They never start a native dialog, OS opener, WSL process, power inhibitor or live network request, inspect personal permissions, record audio or use real keys.

The [reviewed platform conditions](../../tools/caseguard/reviewed.tsv) allow four additional [CLI installation tests](cli_install_parity_tests.blood) on macOS and Linux. The two protected-location tests exercise simulated authorization and provide partial coverage. Three [keep-awake cases](keep_awake_platform_tests.blood) cover the guarded macOS and Linux branches with simulated inhibitors. The following updater lines have separate offline coverage and stay outside the pair map. The three `update-label.test.ts` declarations use [desktop badge tests](../../apps/desktop/system_update_label_tests.blood).

| File under `apps/desktop/test` | Guarded lines | Generated lines | Native coverage |
| --- | --- | --- | --- |
| `updater.test.ts` | 275, 309, 385, 404 | 429, 690 | [macOS policy and shutdown](updater_parity_tests.blood), [AppImage rollback](update_image_tests.blood), [late replies](update_restart_tests.blood) |

From the repository root, verify the package with its workspace dependencies.

```sh
export EXTRA_PKGS="settings workspace gitops knowledge models"
.local/verify platform test packages/platform --engine native --release
.local/verify platform check packages/platform
.local/verify platform lint packages/platform
```

An isolated package with no host consumer produces an unwired-export warning for the required public `call` function. Wiring the host resolves it. The four consecutive string parameters follow the shared dispatcher contract.

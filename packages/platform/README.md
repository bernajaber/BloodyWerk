# Native platform services

`platform.methods()` lists the supported RPC names. `platform.call(name, args, root, cwd)` takes a JSON argument array as text and returns a JSON envelope with either `ok: true, value` or `ok: false, error`. The host supplies the standard Blood filesystem, environment, process, clock, network and random services. The package depends on `bw` and the workspace `settings` package. It uses no external Blood packages.

The port implements 32 of the 33 upstream invocation names in the six assigned groups, plus `pickFolders` and `wslDistros`. Five additional names support local confirmation, native browser opening, layout and power management. There are no Electron renderer push events.

## Host integration

- Link the package using `Dep { name: "platform" }`. The only platform-specific FFI is confined to the optional macOS authorization probe. The entry point `platform.microphone.main` builds a separate executable. On macOS, build with `blood build platform.microphone.main -o bloodywerk-mic`, then package and sign it beside `werk`. Leave it out on Linux. The main RPC path does not need raw framework authority.
- Keep the desktop-only methods local, including `platformConfirm`, `browserLaunch`, `platformBrowserLayout`, `platformRunningWork` and `platformHoldAwake`. The worker calls `werk rpc platformHoldAwake '[]'` with a single-use lease identifier in a minimal environment. Route it to this package using the same `BLOODYWERK_HOME`. It must be able to run concurrently with the initiating RPC.
- Use the original app root for development-profile management. After a selection change, the host can reopen its stores using the `path` from `devData`. The UI can read `appearance` from the same result. This package cannot restart other host processes or modify another package’s open stores.
- At startup, call `setKeepAwake` with `[{}]` to apply a saved preference. Pass `platformRunningWork` an upstream `RunningWork` snapshot on changes and at least once per minute during active turns. Send `[null]` when the source becomes unavailable. Without these reports, agent mode remains inactive and `updateRunningWork` returns `null`.
- While `updateState.manualRequest.status` is `waiting`, send fresh work reports every two seconds, including when idle. Only a work report can advance a deferred request. Show **Open release page** and **Cancel** in the desktop UI. An `opened` status acknowledges the browser handoff. The app cannot determine whether a package was verified or installed.
- Update the `VERSION` constant in `update.blood` alongside the CLI and desktop versions for releases. The current version is `0.1.0`.

Local state lives under `<root>/platform`. Paths supplied by RPC clients cannot choose an installation target, executable, reset directory, network endpoint or process to terminate. Data files are replaced atomically, and state transitions that need read-modify-write use sibling locks. An existing symlink in place of a managed directory is rejected.

## System and development data

| Method | Arguments | Behavior |
| --- | --- | --- |
| `pickFolders` | `[]` or `[absoluteInitialDirectory]` | Opens a multiple-folder chooser and returns an array of canonical directory paths. Cancellation returns `[]`. |
| `wslDistros` | `[]` | On Windows, returns WSL 2 entries as `{name,default,rootPath}`. Other systems and an unavailable WSL service return `[]`. |
| `cliInstallStatus` | `[]` | Reports `missing`, `installed`, `other` or `unavailable`. Installed status includes `managed`, `onPath` and an optional `shadowedBy` from the host’s current PATH. |
| `installCli` | `[false]` or `[true]` | Installs a symlink at `~/.local/bin/werk` on macOS or Linux. Only `true` permits replacing an existing symlink. Regular files and directories stay in place. |
| `uninstallCli` | `[]` | Asks the user before removing a link to the current launcher. |
| `fullDiskAccessStatus` | `[]` | Opens and closes the macOS TCC database without reading it. Returns false on other platforms or when the probe fails. |
| `openFullDiskAccessSettings` | `[]` | Opens the macOS Full Disk Access panel. |
| `keepAwake` | `[]` | Reads `{mode, keepDisplay, active}`. Only a live, acknowledged lease counts as active. |
| `setKeepAwake` | `["off"]`, `["agents"]`, `["always"]` or `[{"mode":"agents","keepDisplay":true}]` | Accepts partial updates, including `[{}]`. Starts or releases the system inhibitor when needed. |
| `platformRunningWork` | `[{"agents":[{"threadId":"t","title":"Build","waiting":false}],"commands":0,"queued":0}]` or `[null]` | Supplies host activity. Reports expire after two minutes. Only active agent threads count for agent mode. |
| `platformHoldAwake` | `[]` | Internal worker restricted to a matching random lease. Waits under the native inhibitor until the owner exits or the lease changes or expires. |
| `devData` | `[]` | Returns `active`, `onStable`, `stablePath`, `path`, `profiles` and `appearance`. Each profile includes an id, name, creation time and the number of entries in its Werk threads directory. |
| `devDataUse` | `["fresh"]`, `["clone-stable"]`, `[id]` or `[null]` | Creates or selects a managed folder or returns to the original data directory. A live takeover of another installation is unsupported. |
| `devDataDelete` | `[id]` | Asks the user before archiving an inactive, recognized profile in `platform/discarded`. It can be recovered manually. |
| `devDataReveal` | `[]` | Opens the selected directory in the system file manager. |
| `devAppearance` | `["light"]`, `["dark"]` or `["system"]` | Persists the requested theme for the desktop consumer. |
| `factoryResetWorktrees` | `[]` | Conservatively lists checkouts found under the selected folder’s upstream `worktrees` layout. File counts are `null` because no repository commands run. |
| `factoryReset` | `[]` | Asks the user before archiving the active development profile’s data and recreating its empty data directory. A general app or user-home wipe is unavailable. |
| `takeFactoryReset` | `[]` | Consumes the selected profile’s reset marker once. |
| `platformConfirm` | `["uninstallCli",true]`, `["devDataDelete",id,true]` or `["factoryReset",activeProfileId,"RESET"]` | Explicit local confirmation when the caller has already obtained consent. Performs the single named operation immediately and returns its result. |

The upstream uninstall, profile removal and reset calls use a native prompt with Cancel selected by default. macOS uses a fixed dialog script through `/usr/bin/osascript`, with the label passed as one data argument. Linux uses `/usr/bin/zenity` in plain text mode. A missing panel, cancellation or timeout fails closed. A local CLI without a desktop can use `platformConfirm`. No approval is stored for later actions.

Folder selection uses a fixed macOS `choose folder` dialog or Linux Zenity. The optional starting directory defaults to the local home folder. The caller cannot preselect an answer. The picker accepts at most 256 distinct directories, rejects control characters, and reports an unavailable dialog as an error. There is no Windows folder chooser. WSL discovery uses only the system `wsl.exe -l -v`, with a five-second timeout and UTF-8 or UTF-16LE decoding. It excludes Docker Desktop distributions and WSL 1. It never starts a distribution. Discovery does not implement a Windows worktree backend.

The launcher is the packaged `werk` beside the process or an absolute `BLOODYWERK_CLI` ending in `/werk`. It must be an executable regular file without group or other write access. No shell profile, system directory, admin prompt or PATH variable is modified. Replacing a symlink requires filesystem support for atomic exchange. Replacement and removal verify the previous link’s target and file identity in a private staging directory before deleting it. If a concurrent writer displaces another entry, the error reports its recovery path.

macOS uses `/usr/bin/caffeinate`. Linux uses `/usr/bin/systemd-inhibit` with sleep and optional idle inhibition. Display handling depends on the desktop environment. Missing utilities and failed starts return errors. When launched from the CLI the owning process is its parent, such as the desktop or an interactive shell. Stopping a lease changes the on-disk token. The worker checks it twice a second and checks process liveness using signal zero only.

Cloning is a bounded import of portable entries from the original Werk data layout. The allowlist covers workspace and settings JSON, threads, memory, usage, bot and routine metadata, canvas themes, questioners and the usage cache. These files can contain private data. The importer excludes authentication files, databases, worktrees, caches outside the allowlist, lock files, hidden entries and devices. Linked files are refused. Limits are 64 MiB, 4,096 entries and 16 levels. A root without any recognized entries returns an error. Reset and archival refuse a profile with a host lock, repositories, workspaces, worktrees or a top-level Git checkout. Close other users of a profile first.

## Browser and link cards

| Method | Arguments | Behavior |
| --- | --- | --- |
| `browserTabs`, `browserOpen`, `browserClose` | `[]`, `[threadId]`, `[tabId]` | List, create or close thread-owned tabs. Closing drops the local history. |
| `browserNavigate` | `[tabId,input,options?]` | Saves a normalized web address or a DuckDuckGo query. Optional booleans are `loopbackOnly` and `openExternal`. Only a direct user gesture should set `openExternal:true`. |
| `browserGo` | `[tabId,"back" or "forward" or "reload"]` | Moves through saved history. Reload asks before reopening the address in the system browser. Stop must be handled there. |
| `browserLaunch` | `[tabId,true]` | Explicitly opens the current address using macOS `open` or Linux `xdg-open`. |
| `browserSetCurrent`, `browserSetBounds` | `[tabId]`, `[tabId,{x,y,width,height} or null]` | Stores focus and layout metadata for a native consumer. |
| `platformBrowserLayout` | `[]` | Returns `{current,tabs:[{id,bounds}]}`. |
| `linkPreview` | `[httpsUrl]` | Returns the upstream `ok`, `unsupported`, `not-found` or `error` result for a supported item. |

The native browser owns rendering. Local snapshots report the host as the title and no pending local load. A successful launch means the OS opener accepted the request. The host cannot observe redirects or final page success, capture thumbnails, stop external loads, embed a browser or control the user’s existing tabs. `browserThumb` is therefore omitted. Loopback-only navigations to other hosts return a transient `loadFailed`. Loopback-only entries cannot be handed to an external browser because redirects would escape that restriction. Each of up to 100 tabs retains at most 100 history entries, with an 8 MiB aggregate storage limit. Addresses stay on disk. Avoid sensitive queries or paths. Embedded logins and common authentication and signature parameters are refused.

GitHub issue and pull request cards require `BLOODYWERK_PUBLIC_PREVIEWS=1` for anonymous access or `BLOODYWERK_GITHUB_TOKEN` for authenticated access. Linear issue cards use `BLOODYWERK_LINEAR_KEY`. The returned Linear issue URL must match both the requested workspace and issue key. Only validated identifiers are sent to fixed API endpoints. No arbitrary URL is fetched. Plain or other unmanaged connections return `unsupported`. No MCP connection lookup or persistent card cache is used.

## Voice and releases

| Method | Arguments | Behavior |
| --- | --- | --- |
| `voiceMicStatus` | `[]` | Reports AVFoundation authorization for the macOS probe’s responsible process. Without a supported probe the result is `unknown`. |
| `voiceRequestMicPermission` | `[]` | Opens macOS or GNOME microphone privacy settings if permission is unresolved and checks again. No access is assumed. |
| `voiceRealtimeConnect` | `[{"sdp":"…","model":"…","voice":"marin","outputModalities":["audio"]}]` | Exchanges an OpenAI WebRTC offer for `{sdp,model}`. Only `sdp` is required. Default model selection falls back on provider model-unavailable responses. |
| `voiceRealtimeSession` | `[{"provider":"google" or "xai","model":"…"}]` | Returns a WebSocket URL with a short-lived Gemini token or a separate xAI subprotocol. Model is optional. |
| `updateState`, `updateCheck` | `[]` | Reads the cached release state or explicitly checks the public `bernajaber/BloodyWerk` release list. |
| `updateInstall` | `[]`, `["now"]`, `["idle"]` or `[when,queuedCount,source]` | Opens the checked newer release in the default browser now, or requests a deferred manual update. Optional source is `navbar`, `notice` or `settings`. |
| `updateCancelRestart` | `[]` | Cancels a waiting manual update. Repeated cancellation is safe. An already opened page stays open. |
| `updateRunningWork` | `[]` | Returns the most recent fresh host report or `null`. |

Enable `featureFlags.voiceControl` in Settings to use the settings package’s provider resolver for OpenAI, Google or xAI. Only API keys bound to the provider’s official endpoint are eligible. Subscription and custom endpoint credentials are rejected. For an environment-only setup, set `BLOODYWERK_VOICE=1` and `OPENAI_API_KEY`, `GEMINI_API_KEY` or `XAI_API_KEY`. Setting `BLOODYWERK_VOICE=0` disables signalling even if the preference is enabled. The caller must protect the short-lived session result and supply consent, media capture, WebRTC or WebSocket transport and playback. The permission method opens settings and does not start recording, trigger a first-use consent dialog or register a global shortcut.

Network requests use `/usr/bin/curl` with system TLS, an empty credential environment, no redirects, a 15-second transfer timeout, a 2 MiB response cap and private stdin for request data. A manual release is reported as `status:"idle"` with `manual:true`, `next` and a fixed GitHub `releaseUrl`. The five highest stable semantic versions among the ten returned releases are kept.

Only an explicit `updateInstall` request can initiate a handoff. A successful check must have found a newer stable version. The update target is always the corresponding `bernajaber/BloodyWerk` release page. No binary is downloaded, executed or installed and no restart is scheduled. The user chooses and verifies the package. The app never reports `ready` or `installing`. A `now` request waits if more work is queued than the caller acknowledged. An `idle` request waits for ten seconds of reported inactivity. A new task resets that interval. Deferred requests expire after one hour, and a changed release or opener failure is reported as an error. The additional `manualRequest` state records `waiting`, `opening`, `opened`, `canceled`, `expired` or `error`. Reading state or checking releases never opens a page.

## Source and verification

The upstream references are Werk’s desktop `electron-env.ts`, `cli-install.ts`, `full-disk-access.ts`, `keep-awake.ts`, `dev-data.ts`, `factory-reset.ts`, `browser.ts`, `updater.ts` and `voice.ts`, the host’s project handlers, `wsl.ts`, browser scripts, link-preview resolvers and voice handlers, and the protocol’s IPC and link-preview definitions. Fixture tests adapt examples from the desktop and host suites. They never start a native dialog, OS opener, WSL process, power inhibitor or live network request, inspect personal permissions, record audio or use real keys.

From the repository root, verify the package with its workspace dependencies.

```sh
export EXTRA_PKGS="settings workspace gitops knowledge models"
.local/verify platform test packages/platform --engine native --release
.local/verify platform check packages/platform
.local/verify platform lint packages/platform
```

An isolated package with no host consumer produces an unwired-export warning for the required public `call` function. Wiring the host resolves it. The four consecutive string parameters follow the shared dispatcher contract.

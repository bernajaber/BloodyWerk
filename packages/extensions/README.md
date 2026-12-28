# Extensions

This package implements the 26 Werk mod RPCs, four theme RPCs and two keymap RPCs in Blood 0.0.25. The only package dependency is `bw`. Discovery, validation, UI projection, state, encryption, ZIP framing and DEFLATE run in Blood. No plugin source is evaluated.

## Host integration

Add `Dep { name: "extensions" }` to the dispatcher's dependencies and route the names in `extensions.methods()` to this entry point.

```blood
pub fn call(name: str, args: str, root: str, cwd: str) -> str
    needs { std.sys.Fs, std.sys.Env, std.sys.Clock, std.sys.Process, std.sys.Random }
```

The host supplies a trusted absolute private app-state directory as `root` and an absolute active project directory as `cwd`. The RPC arguments are a JSON array. Responses are `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}`. Void responses have `value:null`. Unknown names produce `Unknown method`. Duplicate keys, non-finite numbers, invalid tuples, excessive nesting and oversized documents are refused.

Mods and themes stay under the two supplied directories. The keymap has a separate configuration location described below.

| Location | Purpose |
| --- | --- |
| `root/mods/<folder>/mod.json` | User mod. A valid declarative user mod starts enabled when ready. |
| `cwd/.n8n-werk/mods/<folder>/mod.json` and `cwd/.n8n-loop/mods/<folder>/mod.json` | Shared mods that need approval. User mods win an ID collision, followed by the current and legacy workspace roots. |
| `root/extensions/config.json` | Optional `{"mods":false}` disables the entire mod namespace. `BLOODYWERK_MODS=0`, `off` or `false` also disables it. The enclosing host can apply its own feature flag before dispatch. |
| `root/extensions/mods.json` | Versioned atomic state under a sibling advisory lock. It holds groups, installation records, settings, storage, encrypted secrets, UI diagnostics and pending sessions. A corrupt file produces an error without being overwritten. |
| `root/extensions/exports/` and `root/extensions/imports/` | Uniquely named outgoing bundles and private, short-lived held archives. |
| `root/themes/` and `root/icon-themes/` | Theme CSS and file-icon packs. |
| `keymap.json` and `keymap.schema.json` | User keymap and completion schema in the selected config directory. |

This call boundary exposes one project. Its workspace ID is `project-` followed by the first 20 hex digits of SHA-256 over the normalized `cwd`. Use the returned `workspaces[0].id` in UI context and scoped calls. The store accepts other explicit workspace IDs for caller-managed projects. The caller must authorize the active project and the supplied ID. There is no project or bot registry in this package.

## Call shapes

Each example shows the entire `args` value. IDs, tokens and workspace names are illustrative.

| Method | JSON arguments | Result |
| --- | --- | --- |
| `modsList`, `modsRefresh` | `[]` | Fresh `ModsView` |
| `modsRetry` | `["sample"]` | Rescan, clear diagnostics when approved and retain the current enabled flag |
| `modsSetEnabled` | `[{"id":"sample","enabled":true}]` | Updated view |
| `modsSetWorkspaces` | `[{"id":"sample","workspaceIds":["one","two"]}]` | Updated view. `null` allows all, `[]` allows none |
| `modsApprove` | `["sample",false]` | Record approval. Omitting the second argument requests enablement |
| `modsSetGroup` | `[{"id":"sample","groupId":"workspace"}]` | Updated view |
| `modsSetSettings` | `[{"id":"sample","settings":{"limit":8},"workspaceId":"one"}]` | Updated view. Omit `workspaceId` for global, set a value to `null` to reset |
| `modsSetSecrets` | `[{"id":"sample","secrets":{"TOKEN":""}}]` | Clear a declared secret or encrypt a nonempty replacement |
| `modsSetPaused` | `[true]` | Suspend registrations and cancel pending prompts |
| `modsCreateGroup` | `[{"name":"Code review"}]` | Updated view |
| `modsRenameGroup` | `[{"id":"code-review","name":"Reviews"}]` | Updated view with stable group ID |
| `modsDeleteGroup` | `["code-review"]` | Move members to General, which cannot be removed |
| `modsSetGroupEnabled` | `[{"id":"workspace","enabled":true}]` | Change eligible members without approving any |
| `modsRemove` | `["sample"]` | Remove the active installation and its state, then rescan |
| `modsOpenFolder` | `[]` or `["sample"]` | Guarded desktop reveal |
| `modsExport` | `[{"modIds":["sample"],"includeSettings":true}]` | `{path,count}` under the exports directory |
| `modsOpenImport` | `[{"base64":"…","filename":"shared.werkmod"}]` | `{token,filename,exportedAt,mods}` with review files, permissions and conflicts |
| `modsApplyImport` | `[{"token":"…","items":[{"id":"sample","enable":true}]}]` | `{view,importedCount,enabledCount,needsSetupCount}` |
| `modsDiscardImport` | `["…"]` | Invalidate the selected held import |
| `modsRpc` | `[{"id":"sample","method":"read","workspaceId":"one","payload":{}}]` | Declared method result |
| `modsUiList` | `[]` | `ModUiSnapshot` with scoped contributions |
| `modsUiRender` | `[{"modId":"sample","kind":"panel","slotId":"note","context":{"workspaceId":"one"}}]` | `{kind:"view",view:ShowViewInput}` |
| `modsUiAction` | `[{"modId":"sample","kind":"command","itemId":"edit","context":{"projectId":"one"}}]` | Linked RPC result |
| `modsPromptRespond` | `[{"requestId":"…","cancelled":false,"value":"note"}]` | Complete a pending text, pick or confirmation request |
| `modsReportUiError` | `[{"id":"sample","message":"Cannot show panel"}]` | Retain up to 100 diagnostic messages per installation |
| `themes`, `iconThemes`, `keymap` | `[]` | `UserTheme[]`, `UserIconTheme[]` or `{path,ops,error?}` |
| `openThemes`, `openIconThemes`, `openKeymap` | `[]` | Prepare missing starter content and request guarded folder reveal or keymap editing |

## A working declarative mod

[Project note](examples/project-note/mod.json) is a complete installation. Put its directory under `root/mods` or a workspace mods directory. For a workspace installation, review `modsList` and call `modsApprove` with `["project-note"]`. Call `modsUiAction` for command `edit` with the workspace in `context`. Present the returned prompt and send the answer to `modsPromptRespond`. Rendering panel `note` reads the saved workspace value. The transport example in `extensions_tests.blood` also exercises export, preview and import.

Werk's original registration callbacks live in executable host modules. This port provides a native JSON declaration for the registrations. Add `ui` and `rpc` objects to `mod.json`, or put both in one adjacent `ui.json` with those two top-level keys. Use one location only. A declared `host` entry is inspectable and distributable as inert source. It cannot activate, even after approval. The upstream JavaScript runtime does not implement these extra native declarations.

A declaration's `rpc` object maps method names to one of the following operations.

| Declaration | Behavior |
| --- | --- |
| `{"op":"value","value":"pong"}` | Return static JSON |
| `{"op":"settings.get","key":"heading"}` | Resolve workspace override, global override, manifest default, then null |
| `{"op":"storage.get","key":"body","scope":"workspace"}` | Read a private key, returning null if absent |
| `{"op":"storage.set","key":"body"}` | Store the argument payload. A declared `value` overrides the payload |
| `{"op":"storage.delete","key":"body"}` or `{"op":"storage.all"}` | Delete a key or return the selected bucket |
| `{"op":"effect","effect":{"kind":"open-panel","panelId":"note"}}` | Return a checked renderer request |
| `{"op":"prompt","key":"body","scope":"workspace","prompt":{"kind":"prompt","title":"Edit"}}` | Return a one-shot request. A successful answer writes to the given key |

Storage and prompt targets default to global scope. Workspace scope requires an explicit allowed ID. Keys are fixed by the declaration. Storage is bounded to 64 KiB per value, 256 keys and 512 KiB per bucket, 200 workspace buckets, and 16 MiB for the entire state document. Prompts expire after five minutes and are tied to the installation, content hash, active project and workspace. Switching projects leaves the prompt open. Respond from its original project. Plain prompt answers are ordinary data and must never be used for secrets.

`ui.slots` is required for UI declarations, prompts and effects. `ui` uses the snapshot array names `panels`, `railPages`, `artifacts`, `commands`, `threadBadges`, `threadMenus`, `workspaceMenus`, `sourceControlMenus`, `statusPills` and `composerBanners`. Each entry has an `id`. Commands and menus use `rpcMethod` and optional `rpcPayload` in place of a callback. A page declares `view` with a Werk `title` and `spec: {root,elements}`. Rail sidebars accept a native navigation tree or a view. Render kinds are `panel`, `rail`, `rail-sidebar` and `artifact`. Action kinds are `command`, `thread-menu`, `workspace-menu` and `source-control-menu`.

The view validator checks the Werk component vocabulary, properties, bounded tree structure, child references, tab counts and local `on.press` RPC links. A `Text` or `Headline` may add `bind: {"setting":"heading"}` or `bind: {"storage":"body","scope":"workspace"}`. Resolved values become display text. The original text is the fallback. Active HTML, browser links, dynamic expressions and reply actions are excluded.

Supported effect kinds are `notify`, `open-panel`, `close-panel`, `open-rail`, `open-artifact` and `open-file`. Navigation names must refer to this mod's registered slots. `open-file` requires `workspace.read` and an existing regular, non-linked file under `cwd`. No editor, network connection or process is started by a mod. The caller receives JSON data. Treat arbitrary RPC values as untrusted data and never automatically dispatch a result based only on a `kind` field.

## Review, storage and distribution

- Workspace approval binds to the folder and SHA-256 over sorted relative paths, byte lengths and contents. Changes to distributed files, including nested assets, require a new review. Hidden files, dependency directories, symlinks and multi-linked files are excluded. An invalid manifest or native declaration remains inactive with an explanatory error and readable review files where available.
- The review list prioritizes `mod.json` and `ui.json` up to their 256 KiB limit. It shows up to 12 files including other text files of at most 64 KiB each. Approval rejects a change since the most recent view of that installation. The upstream approval request carries only an ID and an optional boolean, so this comparison is shared between windows. Call `modsList` before approval to establish the initial review snapshot.
- Each installation has a distinct identity based on scope, folder and ID. Neither approval nor storage passes to a shadowing installation. Pausing and disabling deny rendering, actions and direct RPC. Omitting a workspace cannot bypass a workspace allowlist.
- `BLOODYWERK_MOD_KEY` must be a host-supplied 32-byte key encoded as 64 hex characters. The host must keep this environment isolated from untrusted children. Each value uses a random nonce and ChaCha20-Poly1305 with the installation identity and secret name authenticated. State contains ciphertext. Views expose `isSet`, never the stored value. A missing or incorrect key keeps existing values locked. For a workspace mod requiring setup, approve with `false` first, configure its secrets, then explicitly enable it. Blood's `std.crypto` is pre-alpha and unaudited. This is a development port without OS keychain integration.
- Export uses a real version 1 `.werkmod` ZIP with `manifest.json` and `mods/<id>/...`. Only explicitly requested declared global setting overrides are exported. The private state, storage, encrypted secrets and workspace settings stay out. Inspect mod source before sharing, since ordinary files authored inside the mod folder are included.
- Import accepts base64 input. Four preview tokens are held for up to 30 minutes. A token names a private archive whose digest is checked again before apply. The preview shows identical, replacement and workspace-shadow conflicts, permission additions and unconfigured MCP servers. Selection validates every destination before staging. All selected folders are staged and swapped together, rescanned and verified, then state is committed. Ordinary failures roll back folder swaps. Existing settings, group, storage and encrypted secrets survive replacement. A missing required secret, unavailable MCP connection or disabled executable host keeps the mod off and increments `needsSetupCount` when enablement was requested.
- Limits are 25 MiB compressed and expanded, 5 MiB per file, 2,500 entries, 200 files per mod and 100 mods per bundle. ZIP32 stored and raw DEFLATE entries are supported. The reader checks CRC32, declared and actual sizes, local and central paths, duplicate and conflicting names, special file modes and entry ranges. It rejects encryption, ZIP64, multi-disk archives and unexpected data.
- Replaced or removed directories remain recoverable as hidden `.backup-…` and `.removed-…` siblings. Workspace removal requires current approval. There is no automatic backup purge or crash-recovery journal. After a hard interruption, inspect hidden staging/backup directories before retrying.

## Appearance and remaining integration

Theme enumeration reads `theme.css`, derives names, sorts packs and inlines bounded local images. External or unresolved CSS references remain text. A renderer applying user CSS needs its own content security policy. File icons require a version 1 `theme.json` at the pack root or in `icons/`. Static SVG geometry is accepted under byte and mapping quotas. Scripts, event attributes, style rules and external references are refused. Mod icons additionally accept Lucide-style names and bounded PNG/WebP data with valid signatures.

Keymaps support JSONC comments, trailing commas, strict fields, separate platform sections, removals before additions, multi-command bindings and path-specific errors. Invalid and oversized files apply zero operations. A starter keymap and its schema are created on explicit open. Custom schemas and linked schemas are preserved.

`--data-dir`, `BLOODYWERK_HOME`, `WERK_DATA_DIR` and `LOOP_DATA_DIR` select a private native keymap. That choice wins even when its path matches a moved Werk home. For a default profile, `N8N_LOOP_CONFIG_HOME` takes precedence over `N8N_WERK_HOME`, `N8N_LOOP_HOME` and `ROKURA_HOME`. Otherwise an existing native keymap stays in place, and new profiles use `$XDG_CONFIG_HOME/loop` or `~/.config/loop`. A read leaves original files and completion schemas untouched. Only an explicit `openKeymap` request can create the starter or update a generated schema.

A cloud-only host returns no path and refuses editing. In Vim mode or on the Keys tab, each window independently checks the location against its profile, refuses linked parents and watches for changes including atomic saves and directory replacements. It asks the host for the new mapping after a stable change.

The three appearance open calls and `modsOpenFolder` prepare paths even in headless mode and return an explicit error when desktop reveal is disabled. `BLOODYWERK_ALLOW_DESKTOP=1` enables Finder reveal on macOS or directory opening via `/usr/bin/xdg-open` on Linux, using fixed programs and structured arguments. For a keymap, the desktop first tries the text editor on macOS or the file association on Linux, then reveals the file if opening fails. Tests use a recording desktop service. No native save or open picker is wired. Export returns its generated path. Import without base64 gives an error.

Each RPC rescans current state. The two-function interface has no event sink, file watchers, telemetry or native prompt presenter. Refresh snapshots after changes. The host must present prompts and handle any approved UI interaction itself. Browser access, thread/bot APIs, agent tool registration, MCP calls, network calls, executable host lifecycles, script evaluation and sandboxed HTML are deliberately unavailable. Capability declarations remain review metadata. MCP declarations do not establish real bindings. Unknown operations fail.

## Source mapping and verification

The source counterparts are in the pinned Werk `packages/host/src` and `packages/protocol/src/host-api`.

| Werk source | Blood implementation |
| --- | --- |
| `handlers/mod-handlers.ts`, `ipc.ts`, `ipc-channels.ts` | `extensions.blood`, `manager.blood` |
| `mods/mod-manager.ts`, `mods/mod-store.ts`, `mods.ts` | `discovery.blood`, `manifest.blood`, `store.blood`, `groups.blood`, `secrets.blood` |
| `mods/mod-ui-input.ts`, `mods/mod-icon.ts`, `views.ts` | `ui.blood`, `actions.blood`, `images.blood`, `views.blood` |
| `mods/mod-bundle.ts` | `archive.blood`, `bundle.blood`, `install.blood` |
| `handlers/theme-handlers.ts`, `handlers/icon-theme-handlers.ts` | `themes.blood`, `images.blood`, `starters.blood` |
| `handlers/keymap-handlers.ts`, `jsonc.ts`, `vim-keymap.ts` | `keymap.blood`, `keymap_handler.blood`, `starters.blood`, `../bw/keymap_watch.blood` |

From the repository root, run the following commands.

```sh
.local/verify extensions test --engine native --guard
.local/verify extensions check
.local/verify extensions lint
```

The Blood fixtures use isolated temporary directories, generated test values, and an embedded independent ZIP fixture. They exercise the public dispatcher, edits between review and approval, approval invalidation, state persistence, secret authentication, cross-project prompt isolation, UI and workspace rules, themes, keymaps, archive interoperability, late rollback, conflicting destinations and session expiry. No live service, personal data or mod code is required.

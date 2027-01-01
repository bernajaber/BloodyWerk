# Model-controlled panes

In a saved local conversation, ask the model to open a project file beside the chat, move the visible tab to another edge, or close it. The host offers `werk_panes` when a live macOS or Linux renderer has registered. Ephemeral turns, review runs, subagents and server turns have no pane tool. The Windows host still saves manual layouts.

## Model inputs

Each request carries one action. The host supplies the thread, checkout, renderer assignment, workspace permissions and request ID.

```json
{"action":"open","target":{"kind":"file","path":"src/demo.blood","line":7},"split":"right","keep_open":true,"focus":false}
```

```json
{"action":"move","tab_id":"browser:123","pane":"chat","split":"bottom"}
```

```json
{"action":"close","tab_id":"browser:123"}
```

Use IDs from the latest **Workspace layout** snapshot. The provider receives a bounded, quoted snapshot of panes, sidebars, split availability and workspace-enabled mod artifacts. Changes between model requests include newly opened or closed IDs. A tool's own focus or sidebar changes are suppressed for that step and during a 1.5 second grace period. Titles and labels are untrusted data.

| Open target | Accepted fields | Native desktop behavior |
| --- | --- | --- |
| File | `path`, optional one-based `line` | Opens a displayable local text file or image. The host checks the relative path against the thread checkout at submission and delivery. |
| Artifact | `group`, optional `version` and zero-based `page` | Opens a captured artifact from this thread. A missing or null version follows the newest. The native viewer shows the full artifact and accepts only the first page. |
| Browser | Optional HTTP(S) `url` without credentials | Opens a browser tab on macOS. Under read-only policy, a URL needs approval. |
| Mod | `modId`, `artifactId`, optional `title`, `instanceKey` and object `params` | The host verifies a currently active workspace contribution. The native desktop currently rejects mod tabs. |

The native desktop has chat and one workspace pane, with four docking edges. Moving a tab requires `pane`, `split` or both. The host rejects a disallowed split, unknown pane, missing tab or attempt to close chat. A new background thread may open a tab without a prior snapshot. Its request cannot name an unreported pane or tab. An opened tab normally remains after the turn. With `keep_open: false`, the desktop can close a newly opened, untouched tab at turn end.

Closing a terminal is denied under read-only policy. Ask shows a card, and yolo does not. Auto shows one unless a decision model of the embedding host allows the action. For a bot, its access to the `werk` app decides in place of that model: `ask`, the default, shows a card in auto and yolo too, `auto` shows none and `read` denies. The desktop currently directs the user to close terminals manually. Opening a URL needs a card only under read-only policy. A saved permission answers in place of a card, and a saved denial always wins. Without a person to ask, an action that needs a card does not run. The desktop can also refuse a stale target, dirty file or unsupported action. A card is for one use and holds the original target. These are the rules of upstream. Model-supplied approval flags and the standalone terminal package's environment grant cannot approve a model call.

## Renderer handoff

Werk's push channel is implemented as a bounded, local handoff between Blood processes. Each renderer generates a fresh client ID. The following calls use the CLI's normal JSON-array input and `{ok,value}` or `{ok:false,error}` response.

| Local method | Arguments | Result |
| --- | --- | --- |
| `setThreadLayout` | `[threadIdOrNull,layout]` with `clientId`, `canOpenBrowser` and optional `disconnected` | Registers or disconnects a renderer. Only the durable layout is saved for a selected thread. |
| `pollPaneCommands` | `[threadIdOrNull,clientId,canOpenBrowser]` | One assigned command, or null. The renderer checks `targetClientId`, `threadId` and `background`. |
| `ackPaneCommand` | `[{requestId,ok,error?}]` | Completes one delivered request. An error must be a single line of at most 500 UTF-16 units. |

The application refreshes the registration every 20 seconds. The host retains at most 32 registrations and ignores clients older than 60 seconds. It prefers a renderer viewing the target thread, then one with built-in browser support, then the most recent report. A timeout invalidates only the missed registration. A newer heartbeat survives.

A background command stays with its assigned renderer, which can acknowledge acceptance into a bounded in-memory queue. The native client replays it only when the owning thread is selected. A background acknowledgement records acceptance only. Closing the renderer loses deferred actions. Commands are claimed once, with a five-second deadline or 35 seconds for browser opens. An error, timeout or cancellation prevents a late acknowledgement from becoming a successful tool result.

The private state directory holds `terminalhost/pane-clients.json` and `terminalhost/panes.json`. The queue holds at most 256 records and 4 MiB. Delivery clears the command payload. Completed status records are pruned lazily five minutes after expiration or sooner under pressure. Local processes sharing the same state directory and OS user form the trust boundary. Server clients cannot register as desktop renderers, obtain pending commands or acknowledge them. Raw command submission is private to the host.

## Verification and upstream sync

The port follows `packages/host/src/panes/{pane-tool,layout-context}.ts`, the client assignment and timeout handling in `packages/host/src/app-context.ts`, and the nullable layout and directed-command protocol from Werk snapshot `a01daa1`. On upstream changes, check those files together with the renderer command handler and update the host, protocol and desktop fixtures together.

Run the following from the repository root after building the CLI. All test model responses use an isolated loopback fixture. Setting `BLOODYWERK_TEST_BIN` exercises the packaged CLI for file placement and acknowledgement.

```sh
export BLOODYWERK_TEST_BIN="$PWD/build/bin/werk"
blood --frozen test packages/host packages/terminalhost packages/protocol apps/server/rpc_tests.blood -k Pane --timeout 90
```

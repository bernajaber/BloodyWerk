# Application tools

A persistent local conversation can inspect its settings, registered workspaces, Git checkouts and recent threads. Ask the assistant to use a tool by its name or describe the change. A pending approval shows the proposed change. Declining it leaves the action unapplied.

| Tool | Reads | Changes |
| --- | --- | --- |
| `werk_settings` | `show`, `catalog` | `set_model`, `set_effort`, `set_approval_policy`, `set_network`, `set_context_limit`, `set_subagent_model`, `set_subagent_effort`, `add_model`, `remove_model`, `set_theme` |
| `werk_workspace` | `show` | `move`, `create`, `update` |
| `werk_worktree` | `show` | `create`, `switch`, `move_to_project` |
| `werk_threads` | `list`, `check`, `schedules` | `start`, `message`, `update`, `schedule`, `unschedule` |

Direct calls take one JSON object. The model sees the actions available for this turn, their required and optional fields and the permitted ranges. The host checks the exact field set for the selected action, including nested records. It rejects duplicate keys, unexpected fields, malformed types and requests over 512 KiB. Lists supplied by callers take at most 50 entries. Each title takes up to 200 UTF-16 units and each message or prompt up to 20,000.

`find_tools` also lists the enabled tools in the `werk` namespace. The host accepts the older `loop_` prefixes, the `loop` namespace, and an unambiguous `input` in place of `arguments` for `call_tool`. Alias calls pass the same checks. These examples show equivalent requests.

```json
{"action":"catalog","provider":"Anthropic"}
```

```json
{"namespace":"werk","tool":"werk_settings","arguments":{"action":"catalog","provider":"Anthropic"}}
```

## Permissions and review

* Routine, unattended and thread-delivery turns get inspection actions only. A read-only thread can propose a change to the app, because it touches no file. The change shows a card unless a saved rule allows it. A board change and a schedule of the thread itself show none, and mods stay unchanged. Server, ephemeral, review and subagent runs get no application tools here. In its own conversation, a verified bot has all actions of `werk_threads`, as in Werk, also when it is read-only or muted. It starts a thread in any workspace of the user, or messages one, without a card. `update`, `schedule` and `unschedule` show a card unless a saved rule allows changes to threads. The workspaces listed for the bot only say where the sidebar shows it. A saved denial for threads, of the app or of the bot, closes `werk_threads` for the bot and its hidden threads, with `list`, `check`, `schedules` and the actions on its queued messages, and also blocks `message_bot`. That work is an authenticated task and its answer returns to the bot. As in Werk, the task is a normal turn of the target thread. It uses the history, tools, access and saved rules of that thread, not those of the bot. It goes on when the settings of the bot change or the bot is deleted. What the thread must ask for still asks the person there, a denial still blocks, and a read-only thread still changes no file. Full access does not skip the card of an application change, and the message never counts as typed by the person. With `branch`, the thread starts in a new worktree, also without a card. A hidden thread of a bot has the ordinary `werk_threads` tool, with the same cards as an ordinary thread. Its `yolo` policy does not remove a card. The bot's live settings are checked on each call. Other bots, their private threads and bot folders are excluded.
* A matching saved denial blocks a mutation. `ask` pauses for an interactive decision unless a matching saved allow rule applies. `auto` can also start local threads and move checkouts according to `autoThreads` and `autoWorktrees`. Every policy lets a thread manage its own schedules without a card. `yolo` can apply ordinary changes within the current project. Automatically permitted changes still emit an approval event.
* Changes outside the current project show a card under every policy, unless a saved rule allows that kind of change. The same applies to workspace settings, global preferences, switching model routes, policy and network changes, archiving, modifying another thread and messaging one. A change to the settings of a bot shows its card also with such a rule. Without an interactive approver, an action requiring approval fails.
* A request ID authorizes one call. The host rechecks the running conversation, sequence, active checkout, project membership, model and relevant settings. If the access of the thread changed while the card waited, the approved action still runs, and the next action uses the new access. A revision digest binds the request to its original targets. Changes during review can require a fresh request. An approved edit may rename a new workspace, toggle its move option, rename a child thread, choose one of the local places shown on the card, rename a new branch or choose whether to carry reviewed changes. The host rejects replacement prompts, arbitrary paths or injected destinations.
* A move rebuilds the prompt and capabilities in the new checkout. The host clears accumulated grants, pane state and recalled context and skips remaining calls from the old model response. Relative transcript and usage destinations remain in the original checkout. After a step that edits files or runs a command in another registered checkout, a note in the last tool result asks the assistant to offer a move, once per conversation. The note stays with that result in the saved conversation.

## What each tool does

**Settings.** `show` answers in short lines: the policy and access of this thread, what new threads start with, the enabled models with their effort and whether each has a key, and the themes. It says that a key exists or is missing, never which one. `catalog` reads the cached or bundled catalog offline. Use `provider` to see individual models. Without `provider`, `add_model` looks a name up in the default providers and those already in use, and takes the newest match. `set_model` selects an enabled model for this thread. Effort must be supported by that model. `set_context_limit` accepts at least 1,000 tokens up to the model's window or `null` to reset. Subagent overrides also accept `null`. Model, effort, network, context and subagent preferences take effect on the next user message. A policy change takes effect on the next action. Subagents retain read-only permissions. Network preferences cannot relax independent sandbox restrictions. The tool exposes no API keys, saved account records, login flow, custom endpoint management or credential-backed model registration. Use Settings for those operations.

**Workspaces.** `create` accepts absolute local folder paths in `dirs` and HTTPS or SSH Git references in `repos`. A local move requires a registered folder. Repository references must be free of embedded credentials, query strings and fragments. `update` can change the name, icon, sources, memory, shared commit warnings, worktree copy patterns, default placement and machine size. Image input is limited to inline base64 PNG, JPEG, GIF or WebP. Cloud preferences are metadata only on this host. The tool cannot transfer secret files or launch a cloud machine.

On macOS and Linux, `scripts` and `hooks` replace their entire respective lists. Empty lists clear them. `show` answers in short lines. It lists the names and IDs of the saved scripts and hooks and withholds their commands and run logs. The review card shows the earlier commands to the user. For retained entries supply the reviewed command and the existing ID in the original order. Append new entries without IDs. Review source changes separately. The host validates the complete input first and uses the terminal host's individual durable operations. If a later operation fails, inspect workspace settings before retrying because earlier changes can remain saved.

**Worktrees.** A local Git checkout on macOS or Linux provides `werk_worktree`. Supply `branch`, optionally `from`, for a new branch. Use `existing:true` with an available local or remote branch and omit `from`. Use `switch` with `to` set to a worktree ID, an unambiguous name or branch, or `main`. When projects are enabled, `move_to_project` changes membership in this workspace without moving files. `project` on creation and `in_project` on thread start select a group. The host checks the feature flag again when applying the change.

Edits stay in the original checkout by default. Only an explicit review of `create` or `switch` can request a carry. A model-supplied `carry` field is rejected. Git checks the complete file list, index, contents, checkout identities and branch tips before moving edits. A new branch can be renamed only if its starting commit and the reviewed source still match. Git keeps a uniquely named backup stash even after success. If creation succeeds but rebinding fails, the new worktree can remain registered. See [Git and worktrees](git-worktrees.md) for limits and recovery.

**Threads.** `start` creates an unselected thread and queues its first prompt in one workspace transaction. A local checkout selected on the card can replace a proposed new branch. `check` reports linked children in the original place. `list` shows recent active local conversations, optionally restricted by `workspace` or its older alias `project`. `message` queues a labeled message for another thread. A thread that a bot starts is private to the bot unless it passes `for_user`. A visible one takes the app's default access and a private one takes the bot's. A message or first prompt from a bot waits in the queue of the thread while the thread works, while the person types there or was active in the last 45 seconds, and while stage bots still review its card. When the review ends, the check-in turn takes the messages that the stage bots left. Messages of other bots stay in the queue. `queue_list` shows the waiting messages of bots. `queue_update` and `queue_remove` change only a message that the same bot sent and that has not started. Messages that wait when the app closes are sent once after it opens again. These three actions exist only in a bot's own conversation. The schedules of a bot's conversation are its routines, which `werk_bots` changes. `update` can rename, archive or restore. Archiving shows the affected linked children and checks for queued messages, active turns or Git jobs before committing. Archiving the current thread also finishes its turn.

The packaged CLI can deliver a queued message in a detached worker. A private one-use receipt binds the receiver, sender, message, folder and route. It is consumed when the turn start commits. A busy target waits in its own queue. A temporary model endpoint supplied on the command line is never forwarded to another conversation. In that case, or if automatic dispatch is unavailable, the message remains queued for normal delivery. An ordinary queued message cannot mint a worker receipt.

`schedule` accepts a new prompt and a local schedule, or a `schedule_id` to edit an existing routine. A one-time schedule accepts `inMinutes` or a local date and time. Recurrence supports `hourly`, `daily`, `weekdays` and `weekly`. `schedules` lists IDs and next runs. `unschedule` removes a schedule by ID. Execution uses the host's routine scheduler.

```json
{"action":"schedule","prompt":"Review the open work.","schedule":{"kind":"weekly","day":1,"time":"09:00"}}
```

## Implementation and verification

The port tracks the revision in [werk.rev](../upstream/werk.rev). Review `packages/core/src/control/capabilities/app/{app-tool,app-tools,project-tool,settings-tool,thread-tool,worktree-tool,pick}.ts` together with the host's thread starter, settings, project and Git adapters. The corresponding Blood files are `packages/host/app_tools*.blood` and `packages/workspace/app_links*.blood`. The workspace transactions and Git carry helpers are host-only and absent from the RPC registry. Memory, skills, pane actions, bot management and MCP have separate owners. These four tools do not implement credential management.

Build the CLI and run the focused tests from the repository root. The Git fixtures use disposable local repositories. The model fixtures use loopback only. Setting `BLOODYWERK_TEST_BIN` enables the detached worker integration test.

```sh
mkdir -p build/bin
blood --frozen build apps/cli --dev -o "$PWD/build/bin/werk"
BLOODYWERK_TEST_BIN="$PWD/build/bin/werk" blood --frozen test packages/host -k 'App tools' --timeout 180
blood --frozen test packages/workspace -k 'App links' --timeout 120
```

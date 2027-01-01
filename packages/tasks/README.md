# Tasks

The Blood package `tasks` owns bot definitions, schedules, board state, todo records, scratchpads and the dispatch queue. It depends only on `bw` and the standard library. It never starts a timer, executes a prompt, watches a repository or contacts an external service. A host decides when to poll and how to run the work.

## Wire contract

```blood
tasks.methods() -> Vec<str>
tasks.call(name: str, args: str, root: str, cwd: str) -> str
tasks.due(root: str, cwd: str, now_ms: u64) -> str
tasks.finished(root: str, id: str, result: str)
```

The last three functions need `std.sys.Fs`, `std.sys.Clock` and `std.sys.Random`. They expose no failures. Use the absolute application state directory as `root` and the active project directory as `cwd`. All timestamps are epoch milliseconds. `call` accepts an encoded JSON argument array up to 16 MiB and returns `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}`. Unrecognized names return `Unknown method`. `methods` advertises 39 Werk handlers and the desktop board snapshot.

The following tables use names for values, `?` for optional arguments and `null` for an explicit null. A void RPC returns JSON null. Send quoted JSON strings for IDs.

### Bots and schedules

| Method | Arguments | Value |
| --- | --- | --- |
| `listBots` | `[]` | `{bots,status?,last?,requests?}`, keyed by bot ID where applicable |
| `saveBot` | `[idOrNull,bot]` | Saved bot with logical project and conversation IDs |
| `deleteBot` | `[id]` | Null, direct reports move up one level |
| `moveBot` | `[id,index,parentId?]` | Null, omitted parent uses a flat index, null selects the top level |
| `muteBot` | `[id,muted]` | Null |
| `runBotRoutine` | `[botId,routineId]` | Queued dispatch |
| `draftBot` | `[description]` | Editable offline proposal |
| `botActivity` | `[botId]` | Up to 200 significant tool actions, newest first |
| `botPace` | `[botId]` | `{answers,medianMs,slowMs}` over 50 recent completed user turns, or null |
| `listThreadRoutines` | `[threadId]` | Schedules in next-run order, disabled last |
| `saveThreadRoutine` | `[threadId,{id?,prompt,schedule,enabled?}]` | Saved schedule, including next and last run times |
| `removeThreadRoutine` | `[threadId,routineId]` | Null |
| `runThreadRoutine` | `[threadId,routineId]` | Queued dispatch |

`saveBot` accepts a full definition with `name`, `job`, `policy` (read-only, ask, auto or yolo), `mcpServers` and `routines`. Optional fields include `model`, `face`, `shape`, `icon`, `rules`, `access`, `folders`, `workspaces`, `parentId`, `canCreateBots`, `muted` and `triggers`. Retain routine and trigger IDs when editing. Omitted parent, model and appearance survive edits. Clearing a parent uses null. Hierarchy checks include descendants. Muting affects notifications and leaves the schedule intact. `draftBot` recognizes English timing phrases and configured app names without creating a bot or calling a model.

Bot routines take `{id?,prompt,schedule,enabled}`. Each bot allows 20 routines and 20 triggers. Each ordinary thread allows 20 schedules. Thread schedule IDs are scoped to their thread. A bot conversation uses bot routines.

| Schedule JSON | Meaning |
| --- | --- |
| `{"kind":"hourly","minute":15}` | Minute 15 of each hour |
| `{"kind":"daily","time":"09:00"}` | Every day on the host’s local clock |
| `{"kind":"weekdays","time":"09:00"}` | Monday through Friday |
| `{"kind":"weekly","day":0,"time":"09:00"}` | Weekly, with Sunday numbered 0 |
| `{"kind":"once","date":"2028-02-29","time":"09:00"}` | One local calendar minute |
| `{"kind":"once","inMinutes":15}` | One to 525600 minutes from save time, rounded up to the next whole minute |
| `{"kind":"cron","expression":"*/15 9-16 * * Mon-Fri"}` | Five-field local cron extension |

Each next run is strictly after the reference time. A prompt edit preserves a pending occurrence on an unchanged schedule. Saving a past one-off for a bot leaves it off. An enabled thread reminder in the past is rejected. Scheduled one-offs are removed when queued. Manually running a thread reminder consumes it, while manually running a bot reminder retains its scheduled occurrence. A late poll catches up once and advances the next recurring run from the poll time. Archived, paused, context-full or busy conversations wait. At most one routine per conversation is claimed per poll.

Cron accepts minutes, hours, day of month, month and day of week in that order. Lists, ascending ranges, positive steps, three-letter English month and weekday names, Sunday 0 or 7, and `@hourly`, `@daily`, `@midnight`, `@weekly`, `@monthly`, `@yearly`, `@annually` are supported. Two restricted day fields use OR. Seconds, per-job zones and Quartz operators are unsupported. Cron skips nonexistent wall minutes. Werk clock schedules shift through a spring gap. An ambiguous one-off can still use the second occurrence after the first passes. Outside the host timestamp range for timezone lookup, a modern year with matching leap and weekday alignment supplies the offset.

### Boards

| Method | Arguments | Value |
| --- | --- | --- |
| `getTaskBoard` | `[projectId]` | `{projectId,enabled,board,cards}` |
| `enableBoard` | `[{projectId}]` | Board, created bot IDs, model and effort selection |
| `updateBoardConfig` | `[{projectId,board,applyModelToBots?}]` | Null |
| `sendToBoard` | `[{projectId,title,prompt?,stageId?,placement?}]` or `[{threadId,stageId?}]` | `{threadId,stageId,worktreeId,branch,dispatch?}` |
| `moveBoardCard` | `[{threadId,toStageId,reason?,force?}]` | `{threadId,stageId,status,pendingStageId?,pausedForGate?,dispatch?}` |
| `approveBoardCard` | `[{threadId}]` | Move result |
| `removeFromBoard` | `[{threadId}]` | Null, preserves the conversation |
| `deleteBoard` | `[{projectId}]` | `{removedThreadIds,deletedBotIds}` |

A board has one to twelve ordered `stages` with unique IDs, each containing `id`, `name`, `prompt` and `gate` (auto or you). The last gate is always auto in the effective board. Optional `model` and `effort` apply to new conversations. Unconfigured boards expose the default stages with `enabled:false`. If a project is missing from the last workspace catalog, the desktop read returns an empty disabled preset. Board changes require a known project when a catalog is present. Cards include `threadId`, `taskThreadId`, `projectId`, `title`, `stageId`, `status`, `updatedAt` and optional gate, send-back, review and dispatch state. The snapshot excludes archived cards.

Moving forward from a user gate pauses for approval unless forced. Moving backward stores the reason and queues the target prompt. Moving to the same final stage marks it done. Superseding a queued stage cancels its unclaimed prompt. A completed stage can produce reviewer dispatches. Reviewers are correlated by card and originating stage dispatch. Only successful reviewer completions check in. Return `boardFeedback` as a string for one card or an object keyed by visible thread ID for a batch. The last reviewer queues one check-in containing accumulated notes. The host or user must request the next stage move.

### Scratchpads

| Method | Arguments | Value |
| --- | --- | --- |
| `listScratchpadPads` | `[]` | Pad metadata and live entry counts |
| `getScratchpadPad` | `[padId]` | Pad or null |
| `upsertScratchpadPad` | `[{id,title?,description?,kind?,ttlMs?}]` | Saved pad |
| `deleteScratchpadPad` | `[padId]` | Boolean, cascades to entries |
| `readScratchpadEntries` | `[{padId,key?,prefix?,search?,since?,limit?}]` | Newest matching entries, up to 100 |
| `upsertScratchpadEntry` | `[{padId,key,content?,data?,expectedVersion?,actor?,ttlMs?}]` | Saved entry and incremented version |
| `appendScratchpadEntry` | `[{padId,keyPrefix?,content?,data?,actor?,ttlMs?}]` | Entry with a timestamp and unique suffix |
| `deleteScratchpadEntry` | `[padId,keyOrId]` | Boolean |

The trusted storage functions `scratchpad_snapshot(root)` and `scratchpad_prune(root)` return every live entry and the number removed, respectively. A version conflict returns `SCRATCHPAD_VERSION_CONFLICT` with `padId`, `key`, `expected` and `actual` from the same transaction. Missing entries have version zero.

For remote storage, `scratchpad_apply(method, args, previous)` accepts the eight operations above, `snapshot` or `pruneExpired`. It reads a trusted v1 document or an empty initial string and returns a value and the next serialized document. The server must supply the current account's document and commit the result against the same head revision. Clients cannot set the clock or supply a document over RPC.

Writes can create pads implicitly using `padTitle`, `padDescription`, `padKind` and `padTtlMs`. Pad kinds are general, status-ledger and trace-audit. Content and compact structured data each have a 16,000 UTF-16 unit limit. `expectedVersion:0` is create-only. Omit the version for an unconditional upsert. An entry TTL overrides the pad setting, with a seven-day default and maximum. Every operation prunes expired entries inside the lock. An expired entry can be recreated at version one.

### Todos

| Method | Arguments | Value |
| --- | --- | --- |
| `todosSnapshot` | `[]` | `{tasks,sources,syncing,lastSyncedAt?}` |
| `todosSync` | `[sourceId?]` | Refreshed snapshot |
| `todosCreate` | `[{title,source?,notes?,plannedFor?,projectId?,runInLoop?}]` | Task with optional dispatch |
| `todosUpdate` | `[{id,title?,notes?,plannedFor?,projectId?,completed?,statusId?,dismissed?,checklist?}]` | Updated task |
| `todosDelete` | `[taskId]` | Null, restricted to personal sources |
| `todosRunInLoop` | `[taskId,projectId?,forceNew?]` | Task and linked thread, with dispatch for a new thread |
| `todosReply` | `[taskId,text]` | Linked task with queued dispatch |
| `todosMoveThread` | `[taskId,projectId]` | Task with updated task-side routing |
| `todosUnlinkThread` | `[taskId]` | Detached task, conversation preserved |
| `todosPostComment` | `[taskId,body]` | Inner `{ok,error?,transport?,type?}` result inside the RPC envelope |
| `todosUpdateSource` | `[{id,enabled?,scope?,commentMode?,autoRunSection?,defaultList?}]` | Saved source status |

Local tasks support CRUD without a connector. All seven external sources support local file imports. Supply a read-only `tasks-source-<id>.json` under the application root and call `todosSync`. The regular file must be UTF-8 JSON up to 16 MiB. Final-component symlinks are refused. A feed may be an array or an object containing an `items` array. Common list wrappers and selected provider field names are also recognized. Use `externalId` or `id` and `title`, with optional `notes`, `url`, `key`, `labels`, `remoteDue`, `completed`, `remoteStatus`, `statusOptions`, `assignee`, `team`, `priority`, `sourceMeta`, `updatedAt` and scope hints. Supply prefiltered data for scopes without local hints. Duplicate IDs keep the first occurrence. A failed refresh reports the source error and keeps overlays. Plain removes cached assignments when it cannot verify the current user.

| Source ID | Supported local behavior |
| --- | --- |
| `todoist` | Personal tasks, checkbox, due date and comment records |
| `reminders` | Personal tasks and default-list filtering |
| `linear` | Tracker statuses, private planning and comment records |
| `plain` | Triage statuses, customer metadata, assignment filtering and internal notes |
| `github` | Global issue IDs, repository-qualified keys, local dismissal, read-only comments |
| `notion` | Workflow transitions derived from verified local schema options or an explicit `statusProperty:{name,checkbox}` with options |
| `gmail` | Email thread links, local dismissal and local draft records |

Notion files may include `rows` and a `schema` keyed by column name. Each column declares its `type`. Status and select columns accept named `options`, group lists or a `groups` object containing `to_do`, `in_progress` and `complete` lists. Checkbox fields must have a completion-related name. Read-only columns and columns without options expose no writable transitions. When attaching a mirror, supply `schema` alongside `items`. Plain exports accept GraphQL `node` and `data.thread` wrappers, numeric ticket references, labels, customer context and timeline entries.

The host can instead call `tasksSource` with `[{id,items,writable:true}]` to attach a writable local mirror. Mirrors take precedence over files and default to read-only. `[{id}]` reads the local mirror and its comment records. `[{id,detach:true}]` detaches it. Successful local comments carry `transport:"local-mirror"`. Mirror edits stay local. Workflow options require `{id,label,type}`, with type backlog, unstarted, started, completed or canceled. Personal source dates use UTC today and tomorrow. Source overlays keep local plans, dismissals, checklists and task links through refreshes. Auto-run and automatic comment preferences are stored only.

For Plain, include the current user in a file or mirror as `user` with an `id` or display name. The assigned scope prefers exact IDs and uses a name only when an ID is missing. A capture can include a `tools` array with the current user and thread list operations. When a mirror declares its tools, notes require an internal note operation.

The integrated host also supports a saved Plain connection. Sync requests the current identity for **Assigned to me**, filters results locally, and clears stale rows when the scope changes. Posting an internal note requires an explicit write grant for `add_note`, `create_note`, `addNote` or `createNote` on the same account. Customer replies are never used.

## Host integration

### Desktop and CLI runner

Automatic polling starts disabled. On macOS and Linux, a running desktop can poll while the saved switch is on. The Windows desktop doesn't poll yet, so queued work waits there for `runNextTask` or `runDueTasks`. Saving a routine schedules its next occurrence. An explicit manual run can start its own queued dispatch while polling is off. A selected dispatch waits behind earlier work in the same conversation.

| Host RPC | Arguments | Result |
| --- | --- | --- |
| `taskRunnerStatus` | `[]` | `{enabled,queued,running,waiting,nextRunAt,latest}`. A zero next time means no pending schedule or gather window. The latest ID can be null. |
| `setTaskRunnerEnabled` | `[boolean]` | Updated status. Disabling polling leaves existing schedules, active turns and approvals intact. |
| `runNextTask` | `[]` or `[dispatchId]` | Starts one detached worker and returns `{id,threadId,status:"running"}`, or null when no eligible job is ready. An empty argument list requires opt-in. |
| `runDueTasks` | `[]` | Explicit foreground drain. Returns an array of `{id,result}` pairs. |
| `tasksSnapshot` | `[]` | Queue, history, cards and thread metadata without worker tickets or raw results. |
| `tasksRetry` | `[dispatchId]` | New queued dispatch. Live workers and pending approvals block recovery. |

The host provisions a private bot project on save. It resolves the saved model and checkout, checks current permissions, then runs through the ordinary turn, cancellation and approval paths. A detached worker receives IDs and a one-use ticket over stdin. It reads the prompt and authority from the locked task store. Pending actions stay bound to the original conversation and provider route. Use `cancelTurn` with the conversation ID to stop a running or waiting turn.

### Foreground events

When a task store exists, the host forwards ordinary local turns after the workspace commits them, even without terminal hooks. A first turn emits `thread.created`. A question or approval emits `thread.needs-you`, and a completed, failed, cancelled or step-limited turn emits `thread.finished`. A fork inherits its previous turns. Resuming an approval continues the same turn. Archiving emits `thread.archived` once per changed conversation, including linked children in the same checkout. Restoring a thread allows its next archive to fire again.

Scheduled dispatches use their existing claim and finish path. Bot conversations, bot projects, private threads, automations, server turns, reviews and temporary runs are excluded from foreground delivery. A live steer stays in its current turn. Each queued message that starts a new turn can produce a separate finish. Trigger prompts identify the thread by its workspace title and link. A title can include the first line of a message. The foreground adapter omits transcripts, queued messages, approval details, tool arguments, errors and assistant replies. A successful board turn can start a reviewer round. The last successful reviewer queues one check-in in the original conversation.

The task store records the committed sequence and resulting queue changes under one lock. A workspace refresh can update metadata without replaying previous turns. Confirmed deletion clears queued work for that thread, invalidates outstanding worker tickets and closes pending claims. This includes unused threads removed with a workspace group and expired threads removed by archive cleanup. A delivery failure leaves the committed turn intact and records the operation and time in `last-task-delivery-error.json`. The host does not retry foreground actions automatically.

Archiving a thread that is waiting for approval interrupts the turn. The host retires that approval and closes its scheduled claim as interrupted. Restoring the thread permits a new turn. The old action stays invalid. If a worker still holds the thread lock, the next restore or new turn checks the interruption sequence before clearing the saved approval.

### Task store calls

The following names are available directly via `tasks.call`. They are absent from `tasks.methods()`. The host exposes only the runner controls above and keeps the underlying claim operations private.

| Name | Arguments | Effect |
| --- | --- | --- |
| `tasksContext` | `[context]` | Merge selected settings and workspace metadata, returning the count of updated threads |
| `tasksCommitted` | `[receipt]` | Deliver a private turn, archive or restore receipt with the workspace revision and committed thread sequence |
| `tasksEvent` | `[event]` | Match an inbound Loop or enabled mod event and return `{matched}` |
| `tasksModEvent` | `[{modTriggers,event}]` | Refresh the reviewed registry and enqueue a scoped event in the same transaction |
| `tasksModBindings` | `[{target,triggers}]` | Replace reviewed mod subscriptions only if the bot and previous definitions still match |
| `tasksModMessage` | `[message]` | Queue a message from an active channel with the bot’s current grants and a read-only policy |
| `tasksSource` | `[mirror]` | Attach, read or detach a local source mirror |
| `tasksLinkedTodo` | `[{source,id}]` | Look up a saved task outside the visible board for an explicitly linked thread |
| `tasksLinkOf` | `[taskId]` | `{id,source,externalId,key,threadId}` for an unlink, also if the source is off. Null if the task is unknown or Tasks is off |
| `tasksAttachThread` | `[{id,threadId}]` | Save the blank thread that a project start created for a task |
| `tasksClearOverlay` | `[{source,threadId,id?,keepId?}]` | Clear the removed task link and preserve planning details and unrelated links |
| `tasksSnapshot` | `[]` | Read boards, cards, routines, threads, queue and history without raw runner results or event logs |
| `tasksDue` | `[nowMs?]` | Claim work with diagnostic errors in the RPC envelope |
| `tasksNext` | `[dispatchId?]` | Claim one ready dispatch and issue a private worker ticket |
| `tasksBatch` | `[]` | Issue tickets for a foreground drain |
| `tasksStart` | `[dispatchId,threadId,ticket]` | Validate and consume the ticket under the task lock |
| `tasksFinish` | `[dispatchId,resultObject]` | Acknowledge a claim and return the recorded entry or an error |
| `tasksRetry` | `[dispatchId]` | Replace a failed or abandoned running claim with a fresh queued dispatch |

Pass the value of the host's workspace snapshot to `tasksContext`. Optional `projects` and `models` replace their catalogs. Project entries accept `{id,name?,folders?}` or workspace folder sources. Model entries accept `{id,name?,modelId?,enabled?,effort?,reasoning?:{levels}}`. The host can also supply `defaultModelId`, `subagentModelId`, `featureFlags.board` and `featureFlags.todos` as settings aliases. Optional top-level fields include `activeProjectId`, `model`, `subagentModel`, `policy`, `apps`, `enabledMods`, `botTeamMaxDepth` (1–10, default 4), `boardEnabled` and `todosEnabled`. Thread entries merge by ID. Supply `projectId`, `title`, `status` (idle, running, waiting), `archivedAt`, `lastTurnStatus`, `worktreeId`, `branch`, `reviewOf`, `privateTo`, `startedBy`, `contextFull`, `paused`, `unread`, `failed`, `statusSummary`, `events` or `queued` as available. An omitted thread is unchanged, since workspace snapshots can be truncated. Pass `removedThreadIds` only for confirmed deletions. Deletion clears task links, ordinary schedules, cards and unclaimed sends. A tombstone prevents stale snapshots from restoring the conversation. Removing a project from the catalog pauses jobs in that project. Without a catalog or thread metadata the package accepts opaque caller-supplied IDs.

Triggers take `{id?,when,prompt,enabled,gather?}`. A condition uses `{source:"loop",event,match?}` or `{source:"mod",modId,event,match?}`. A host event has `{source,type,at?,threadId?,fields,summary,details?,modId?}`. Each matching field must equal one of its configured strings. Empty lists are unrestricted. Details are `{label,value}` pairs. Loop events cover thread creation, completion, questions, approvals, archives, board transitions and host-reported Git outcomes. Mod events require an enabled mod ID. Gather windows persist for up to 1,440 minutes and preserve 30 events plus an overflow count. A bot accepts up to five waiting trigger messages. A saturated stage reviewer defers the stage notification until it can be queued. A card removed before a gathered batch is claimed is filtered from the outgoing review request. The package suppresses self-triggering, review conversations and work handed off by the same bot.

### Claim and finish

1. The RPC that requests work returns a queued description, directly for manual routines or under `dispatch` for board and todo results. Execute only jobs claimed through `due` or `tasksDue`.
2. `due` returns a raw JSON array after persisting all claims. Each item includes `id`, `kind`, `taskThreadId`, `prompt`, `status`, `createdAt` and `startedAt`. It can include `threadId`, `projectId`, `cwd`, `model`, `policy`, `effort`, `intent`, source IDs and bot settings. The bot's standing instructions are in `job`. A bot's logical project ID is `taskProjectId`. Resolve the actual project and directory in the workspace host.
3. Use `threadId` for an existing workspace conversation. When absent, the runner can use `newThreadWithId(projectId, taskThreadId)` to create a stable background thread. The runner owns thread creation, access and policy enforcement, tools, model execution, approvals, event delivery and any real workspace moves. It should pass along the intent and standing instructions. The package never edits another package's workspace files.
4. Call `finished(root,dispatchId,resultJson)` with a serialized result such as `{"threadId":"real-id","status":"completed","text":"Done","events":[]}`. A later reply uses the bound workspace ID. Mismatched thread IDs fail the transaction. A waiting or awaiting-approval report holds the claim. Deliver the terminal result with the same dispatch ID. Completed acknowledgements are idempotent while retained in history.
5. A later poll skips existing running and waiting claims. Nothing automatically replays a lost claim. After confirming the prior worker has stopped, call `tasksRetry` to create a new ID before waiting replies. Late acknowledgements of the replaced ID cannot complete the new work. Retrying an external action may repeat its effects. The runner must handle external idempotency.
6. On storage errors `due` returns `[]` and `finished` returns normally. The diagnostic RPCs expose errors, and unchanged claims can be inspected or acknowledged again. Calls that fail validation or persistence discard their in-memory changes.

## Storage and scope

`tasks.json` contains version `v:1`, configuration, bots with nested routines and triggers, ordinary thread routines, boards, cards, todos, sources, overlays, mirrors, conversation metadata, queue and recent history. A history entry contains the job and its reported result. The most recent 256 entries fit within a 16 MiB budget, always keeping the newest. Conversation event tails retain up to 4,000 entries within about 2 MiB. `scratchpad.json` contains version `v:1`, pads and entries. Legacy v1 and unversioned pad snapshots gain missing TTLs, IDs, authors and parent pads before pruning. The first occurrence of a duplicate pad/key pair wins. Both files use independent stable sibling locks and atomic replacement through `bw.save`. Document reads reject symlinks, files over 128 MiB, malformed JSON and unknown versions. Keep the application state directory private. It contains prompts, bot settings, source records and reported outcomes in plain JSON.

The port follows Werk's host bot, board, thread-routine, todo, trigger and scratchpad storage modules and the protocol schemas in `host-api`. The local JSON layout is specific to this package. It does not import a TypeScript host database. The runner supplies actual workspace projects, bot folders, worktrees, model calls, approval policies and notifications. Cloud placement is rejected. Enabled live MCP subscriptions require a connected provider and are rejected here. Disabled definitions can be stored. Remote sync, OAuth, database-backed multi-account sharing, repository watches, tool registration and background polling are outside this package. The host owns the `scratchpadChanged`, `threadRoutinesChanged` and `todosChanged` push channels.

## Verification

From the workspace root run `.local/verify tasks check --all-errors`, `.local/verify tasks lint` and `.local/verify tasks test --all-errors`. Tests use disposable roots, simulated clocks and local feed data. They exercise all advertised calls, calendar and DST transitions, trigger batches, stage reviews, source overlays, optimistic writes, competing pollers, recovery, delayed replies and approval resumes. No test starts a real automation, uses credentials or contacts a provider.

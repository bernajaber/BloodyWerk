# Local workspace

The `workspace` package stores projects, groups, thread metadata, event logs, queued messages and local view state. It uses Blood 0.0.25, `bw` for RPC and storage utilities, `gitops` for checkout and job metadata, and `knowledge` for group memory and sync redaction.

## Calling the package

`workspace.methods()` lists 46 case-sensitive names. Call `workspace.call(name, args, root, cwd)` with four strings. Supply `args` as a JSON array, `root` as the absolute app data directory, and `cwd` as the host's current directory. Directory resolution uses the project and checkout registry. The caller provides `std.sys.Fs`, `std.sys.Env`, `std.sys.Process`, `std.sys.Clock` and `std.sys.Random`.

All calls return JSON text. Success has `{"ok":true,"value":…}`. Failure has `{"ok":false,"error":"…"}`. An unknown name returns `"Unknown method"` in the error field. Objects with duplicate keys and requests with invalid arity are rejected before dispatch. All optional arguments below are positional.

### First turn

| Call | Arguments | Successful value |
| --- | --- | --- |
| `createProject` | `[{"name":"Demo","folders":["/absolute/path"]}]` | Selected project. `id` and `projectId` are equal. Includes `name`, `sources`, `groups`, `worktrees`, `createdAt` and `cloud`. |
| `newThread` | `[projectId, worktreeId?, placement?, parentId?, groupId?]` | Selected thread. `id` and `threadId` are equal. Includes `projectId`, `title`, `worktreeId`, `placement`, `status`, `createdAt` and `updatedAt`. |
| `resolveCwd` | `[threadId]` or `[{"projectId":"…","worktreeId":null,"placement":"local"}]` | Absolute path of the first local folder or the registered worktree. A missing worktree ID returns `Worktree not found.` |
| `getSession` | `[]` for the selection or `[threadId]` without changing it | Session settings, projected transcript, delivery state and sequence counters. A blank selection has `threadId:null` and an empty transcript. |
| `appendEvents` | `[threadId, eventsArray]` | `{threadId, appended, nextSeq, totalEventCount}`. The count of appended inputs can exceed the number of new compacted rows. |

`newThread` allocates immediately so a runner can subscribe to the ID and persist a turn. The first user message supplies a short title to an untitled thread. An attachment-only first message uses the filenames. Subthreads inherit the parent's checkout and group and may be nested one level. Use `null` for unused intermediate arguments.

An example `eventsArray` for a complete turn follows.

```json
[
  {"type":"turn.started","text":"Hello"},
  {"type":"assistant.delta","text":"Hi"},
  {"type":"turn.finished","status":"completed","usage":{"inputTokens":1,"outputTokens":1}}
]
```

The store supplies missing `seq` and `sessionId`. Producers may pass sparse, increasing sequence numbers. The whole batch fails on a stale sequence, foreign session, invalid event or invalid turn transition. A cancellation or context overflow marked `withdrawn:true` removes the turn while keeping its sequence numbers reserved. Read `nextSeq` before producing numbered events.

### Projects, groups and workspace updates

| Call | Arguments | Result or effect |
| --- | --- | --- |
| `getWorkspace` | `[]` | Projects, recent and priority thread summaries, active selection, placements, overview, board and pending Git jobs. Refreshes local folder and worktree availability. |
| `getWorkspaceChanges` | `[null]` or `[{"epoch":"…","seq":1}]` | A full workspace with a cursor, a chain of deltas, or `[]` when current. Each delta includes `base` and `cursor`. List changes use `put`, `delete` and optional `order`. Other changes use `set`. |
| `createWorkspaceFolder` | `[{name,parentDir?}]` | Creates one new child folder and returns its absolute path. The default parent is `root/workspaces`. |
| `createPersonalProject` | `[]` | Opens or creates `root/workspaces/Personal` and its project. |
| `updateProject` | `[projectId,projectInput]` | Returns the updated project. Omitted settings are retained. |
| `moveProject` | `[projectId,position]` | Moves the project to the zero-based sidebar position. |
| `deleteProject` | `[projectId]` | Drops the project and its threads, drafts and managed data. Local project folders remain in place. |
| `saveWorkspaceGroup` | `[projectId,group,mode?]` | `create` also seeds a pinned empty thread without selecting it. `edit` changes the name and description. Omitting the mode saves notes and links and preserves current worktree membership. |
| `reorderWorkspaceGroups` | `[projectId,groupIds]` | Reorders named groups, ignoring unknown or repeated IDs. |
| `moveThreadToGroup` | `[projectId,groupId,threadId]` | Assigns a main-checkout thread. Use `default` to clear the group. |
| `moveWorktreesToGroup` | `[projectId,groupId,worktreeIds]` | Moves the worktrees and their threads together. |
| `workspaceGroupImpact` | `[projectId,groupId]` | `{name,worktrees,threads,memories,links,revision}`. The revision includes membership and the memory revision. |
| `deleteWorkspaceGroup` | `[projectId,groupId,revision]` | Requires the current impact revision. Removes unused pinned empty threads and group memory, and unassigns surviving threads and worktrees. |

Project input accepts `name` and either `folders` or Werk's `sources`. A source is `{"kind":"folder","path":"/absolute/path"}` or `{"kind":"repo","url":"https://example.org/team/repo.git","branch":"main"}`. An optional existing `id` retains the source name and identity. Local execution requires an available folder. Repository URLs alone are metadata. Project settings include `icon`, `warnSharedCommits`, `memoryOff`, `worktreeCopy`, `worktreeLocation`, `defaultPlacement` and `machineSize`.

A group has `id`, `name`, `description`, `worktreeIds`, `issueIds`, `linearProjectIds` and `notes`. `taskIds` and `autoLinearStatus` are optional. Explicit `taskIds:[]` clears task links.

Restored folder sources retain their names and IDs without granting access to paths on the sending computer. Legacy projects may supply `artifacts` or named `folders` when `sources` is missing. A folder with no local binding has no broken-path warning. An unavailable worktree from another computer reports that a local checkout is needed. Reconnecting a folder by name reuses the unbound source ID. Duplicate mount names use the first bound folder.

Only changes to the public workspace advance its revision. The last 200 deltas are retained across calls and restarts. An unknown epoch, expired cursor or future sequence returns a full update. The feed keeps all threads in the active project plus pinned unarchived, unread, failed, interrupted, busy and queued threads. Recent threads fill remaining space up to 2,000. Priority threads may exceed that cap. Search and project pages use the complete index.

### Threads, history and views

| Call | Arguments | Result or effect |
| --- | --- | --- |
| `newThreadWithId` | `[projectId,requestedThreadId]` | Creates a main-checkout thread in the background. Returns the thread summary and `threadId`. IDs must match `[A-Za-z0-9._-]{1,128}`, be unique and differ from `.` and `..`. |
| `createReviewThread` | `[projectId,worktreeId?,title?]` | Opens an empty review thread and returns the ID string. |
| `openThread` | `[threadId]` | Selects a thread and returns its summary and `threadId`. |
| `openOverview`, `openBoard` | `[projectId]` | Opens the project page and clears the active thread. |
| `coverThread` | `[covered]` | Tracks whether the active thread is visible. The desktop reports a hidden chat or a background window as covered. Returning to visible chat clears unread, interrupted and failed flags. |
| `prefetchThread` | `[threadId]` | Reads the latest page for a known thread without selecting it. |
| `renameThread`, `pinThread` | `[threadId,title]`, `[threadId,pinned]` | Changes display metadata while preserving recency. |
| `markThreadsRead` | `[threadIds,read]` | Marks the selected set read or unread. |
| `archiveThreads` | `[threadIds,archive,nextThreadId?]` | Archive includes same-checkout descendants, discards queued work, closes unfinished runs as interrupted and selects a fallback. Restore affects only the supplied IDs. |
| `deleteThread` | `[threadId]` | Drops its metadata, managed log and attachments, layout and drafts. Children are detached. The host also stops a running turn and does not wait for its end. Files in the checkout stay. |
| `searchThreads` | `[query,{projectId?,limit?,excludeIds?}?]` | Newest unarchived matches by exact ID or title, project, worktree or branch substring. Default limit 50, maximum 500. |
| `listProjectThreads` | `[projectId,{offset?,limit?}?]` | `{threads,total,hasMore}` including archived rows. Default limit 200, maximum 5,000. |
| `threadEventsSince` | `[threadId,seq]` | `{resumed,events}`. Pass `-1` for all compacted events. A missing cursor returns the entire log with `resumed:false`. |
| `getEarlierThreadEvents` | `[threadId,beforeSeq,limit?]` | `{events,hasMore,earliestSeq,totalCount,omittedFinishedTurns}` before the exclusive cursor. Default 500 rows, maximum requested 20,000, extended to the turn boundary. |
| `getToolCallDetail` | `[threadId,detailSeqs]` | Full `input`, `output` and `scriptSteps` when present, or `null`. Supply one to ten sequences. |
| `forkThread` | `[threadId,turns]` | Opens a new thread with the first N finished turns, settings and available UUID-named attachments. Returns a summary including `forkedFrom` and `inheritedTurns`. |
| `rewindThread` | `[threadId,turns,text]` | Keeps N finished turns in place and queues the edited next message with its original attachments. Returns the queued message. The host sends it. |
| `getViewState`, `setViewState` | `[]`, `[key,value]` | Read the local view-state map or set one value. Passing `null` forgets the key. Repeating a value or deleting an absent key skips the write. View changes leave the workspace cursor unchanged. |
| `getThreadLayout`, `setThreadLayout` | `[threadId]`, `[threadId,layout]` | Read or save the validated pane and tab layout. An unset layout returns `null`. |

Session fields include `projectId`, `threadId`, `worktreeId`, `workspaceGroupId`, `status`, `modelId`, `modelLabel`, `contextWindow`, `threadPolicy`, `threadNetwork`, `threadEffort`, `threadFast`, `threadContextLimit`, `threadSubagentModelId` and `threadSubagentEffort`. The short aliases `policy`, `network`, `effort`, `fast` and `contextLimit` carry the same overrides. The host can supply pricing, spend, sandbox and prompt suggestions. This package leaves them null.

When the host creates a thread or a pinned group conversation, `workspace.create_with_settings` commits the approved defaults with the new row. Children inherit the parent's access settings and, when the model matches, effort, fast mode and context limit. Legacy rows without overrides still follow current preferences. Provider credentials and permission rules are read at use time. The provider's context window remains an upper bound.

The desktop marks the active conversation covered while the window is in the background or chat is absent from the visible panes. A split view with chat still visible counts as watching. Returning to a visible conversation clears its unread, interrupted and failed badges. Messages from bots, scheduled work, app actions and external channels cannot authorize composer-based memory capture, even if the caller supplies a `typed` flag.

The session returns `events`, `queued`, `nextSeq`, `totalEventCount`, `earliestSeq`, `hasEarlierEvents`, `omittedFinishedTurns`, `detailsOmitted` and any project error. The initial transcript targets 400 compacted rows and a projected budget of 512 Ki UTF-16 code units. The latest turn stays intact. Large tool payloads can be requested by `detailSeqs`. Durable compaction joins adjacent assistant deltas, removes redundant tool output, bounds remaining chunks, and shortens oversized provider call IDs except where an artifact depends on the original ID.

### Queue hand-off

| Call | Arguments | Result or effect |
| --- | --- | --- |
| `queueMessage` | `[{threadId?,text,attachments?,intent?,typed?,mode?}]` | Returns the durable message with `id`, `text`, `attachments`, `queuedAt`, `steering` and applicable flags. Defaults to the active thread. Modes are `queue`, `steer` and `interrupt`. |
| `queuedMessage` | `[threadId,messageId,action]` | `send` prioritizes the entry, `steer` and `unsteer` change pending steering, and `remove` drops an eligible entry. |
| `nextQueuedMessage` | `[threadId]` | Peeks at the next eligible message or returns `null`. Honors Git jobs affecting the checkout, manual pauses, composing, recent activity and failed-turn holds. |
| `setThreadActivity` | `[threadId,{"composing":true}]` | Records composer activity. |
| `setBotQueuePaused` | `[threadId,paused]` | Explicitly pauses or resumes the bot queue. `getSession` reports `botQueuePaused` and `botQueuePauseReason` when applicable. |

The host owns live execution, cancellation, steering and the drain loop. Read the next entry while holding the run lock. Supply its `id` as `queueId` and its exact `text` on `turn.started` or `turn.steered`. A successful append acknowledges the entry in the same commit and copies the stored attachments, intent and applicable flags into the event. With no `queueId`, matching text on the next eligible entry also acknowledges it. A peek or failed append preserves the message. Regular work precedes bot tasks. Bot tasks normally wait 45 seconds after user activity or a turn ends.

A queue attachment accepts `{"path":"/absolute/project/file"}` or `{"name":"notes.txt","mediaType":"text/plain","data":{"$bytes":"YWJj"}}`. A byte array also works. The limit is ten files of at most 20 MiB each. Paths must resolve into a bound folder or the chosen worktree. Files are copied without transcoding. Event metadata may instead contain a path string, a path object, or an existing attachment reference. Appending metadata never opens that path.

The live host uses `queue_for_host` to submit messages and `delivery` to recheck the next eligible ID, pending steer or bot wake deadline. An explicit idle `mode: "queue"` stages a desktop draft. A plain idle send that starts immediately returns `null`. A message still waiting returns its saved entry. A raw workspace queue write never schedules a turn. Automatic delivery uses a saved model on the target thread and does not carry a temporary endpoint across turns.

The host can use `change_bot_queue` to edit or withdraw a sender's own task, collect feedback from selected bots, hold bot delivery during a stage, or record activity. The transaction checks ownership and in-flight flags before changing the queue. A bot hold leaves regular user messages eligible.

## Host-only helpers

These functions return the same JSON envelopes and require `std.sys.Fs`, `std.sys.Clock` and `std.sys.Random`. They are separate from RPC discovery. The host should also keep `newThreadWithId`, `appendEvents`, `resolveCwd`, `nextQueuedMessage` and `getThreadLayout` internal.

- `workspace.task_catalog(root, selected)` returns the committed workspace cursor and thread summaries with their next event sequence. Pass a nonempty ID list to restrict the response to those threads. Omitting the list includes all summaries, projects and the active project ID. The helper reads the index without opening transcripts. New local review threads keep a private review marker across title changes. Older records without the marker cannot be identified by title alone.
- `workspace.archive_for_host(root, args)` returns the pre-archive summaries of the threads actually archived. `workspace.delete_for_host(root, name, args)` accepts `deleteThread`, `deleteProject` or `deleteWorkspaceGroup` and returns the IDs actually removed. Groups report only unused conversations that were deleted. Both helpers also need `std.sys.Env` and `std.sys.Process`. Their public RPCs still return null.
- The host uses `files.delete_project_for_host` to remove a project's registered empty legacy folders under `worktrees/<project>/<tree>`. The workspace captures their identity under the index lock. After committing, the host verifies each registration and removes only the same empty directory. A changed folder, a link, a shared path or an adopted or board-managed checkout stays in place. This cleanup leaves the Git registry under `gitops` alone.
- `workspace.change_settings(root,thread_id,patch)` takes a JSON object string. Keys are `modelId`, `policy`, `network`, `effort`, `fast`, `contextLimit`, `subagentModelId` and `subagentEffort`. Omit fields to preserve them and send `null` to clear them. The result contains the session's setting fields and IDs.
- `workspace.interrupt_orphan(root,thread_id,expected_next_seq)` takes the observed `nextSeq` as a `u64`. **Hold the host run lock and verify that there is no pending or resumable run first.** A matching unfinished turn gets a single interrupted finish with usage from its context and subagent steps. Approvals and pending steering clear. Returns `true` on recovery, `false` for an idle thread or stale observation. Reading the session alone cannot interrupt a live producer.
- `workspace.snapshot(root)` exports idle conversations as `{version:1,collections:{projects,threads},threads:{[id]:{version:1,events,messages:[]}}}`. Limits are 20 MiB per log and 256 MiB for the workspace. It excludes local bindings, queue entries, settings overrides, attachment bytes, layouts and account files. It removes known root paths and masks recognized credential fields and patterns. Conversation text, tool data, names and links may still contain sensitive material.
- `workspace.restore(root,snapshot_json)` accepts the snapshot value as JSON text. It adds missing projects, skips metadata-only threads, and extends existing idle logs only when their complete local history matches a prefix. Local settings, queues, bindings, selections and original bytes survive. Rebind an imported folder with `updateProject` before execution. The result is `{projectsAdded,threadsAdded,threadsUpdated,conflicts}` with conflicting thread IDs.

## Storage and scope

The desktop cleans up archived conversations by default, as Werk does. The first check runs 30 seconds after the start and later checks run every six hours, also while other work runs. A smoke test, a snapshot and Windows do not start it. A `werk` command and the server do the same while they stay open, for their own data folder. An ephemeral run, `werk rpc` and a conversation with `--server` do not. The server cleans the profile of its operator. If a pass deleted a conversation, it sends the change to the connected clients. A synced account is a copy of the computers of its owner. The archive window chosen there is not part of that copy, so the server does not clean it. Windows has no cleanup yet, and the setting says so there. To run one local pass explicitly, use `werk rpc sweepArchives '[]'`. This operation is unavailable to remote clients and model tools.

The trusted worker calls `host.sweep_archives(root, cwd)`. It reads `archiveRetentionDays` under the settings lock. The default is three days and zero disables expiration. Concurrent account transfers skip the pass. An expired conversation stays only while a turn runs or waits for an answer, or if it is the conversation of a bot. After a restart nothing waits any more, so an approval from before the start of the host does not keep it. A turn that another process still runs does. The removal of a worktree belongs to the pass that found it. That pass waits for other Git work without a limit, holds no workspace lock meanwhile, and then checks the use of the worktree again. The pass belongs to the program that started it, also if that program is killed or its terminal closes. It looks for the program while it waits and again right before a removal. If the program is gone, the worktree stays. An open conversation, queued messages, a review, and links from cards, routines or other conversations do not keep it. Its composer draft and event logs go with it. Deleted thread IDs remain tombstoned for 90 days so a stale import cannot restore them. The installation marker `workspace/storage-gc.json` stays local.

A conversation that the person deletes, also with its project, takes its pages, its private review folder and the rest of its files in the data folder along at once: previews, comments, code guides and saved subagent histories. On Windows only the histories go yet. If the index cannot be read before the deletion, the pages stay and the host saves a notice. An expired conversation also takes its review folder along.

A deletion does not wait for a running turn or for a queued Git job, as in Werk. The host writes what is left to do in `workspace/deletions` before the deletion commits, with the pages, the MCP follows and the local snapshots of the conversations, and for a project its mod access and its terminals. Right before the commit, with the index locked, it writes the exact conversations that go. It saves the stop of each turn right after it. A private worker of the desktop, the CLI or the server waits for the end of the turns and reviews, removes what they left and goes on with the Git queue. It waits up to 30 seconds. A later start of a program finishes a note that is still there, and a server also tries again every five minutes, for its operator and its accounts. A note for a conversation that still exists does nothing, and no note does anything while the index file is missing or cannot be read. This holds for a conversation, a project and a group, which deletes only its unused pinned conversations.

Even with expiration disabled, a pass can remove unreferenced private thread data after an hour and unqueued staged previews after a day. This includes saved subagent histories and review folders that belong to no conversation in the index. A damaged or missing index removes nothing. It preserves linked or mounted content, project roots, per-account downloads and nonempty legacy worktree directories. The pages that an expired conversation built go with everything in their folder, unless a part of the path below the project folder is a link. The path of the project itself may contain links. A worktree that was replaced by a link keeps its pages. A project uses one pages folder: `.n8n-werk/pages`, or `.n8n-loop/pages` if only that data folder exists. Before the removal a `.rokura` folder becomes `.n8n-werk` and a `previews` folder becomes `pages`, if the new name is free and the old one is not a link.

A worktree that lost its last thread in this pass is removed, unless the current unsent draft is in it. As in Werk, **tracked changes, untracked files, ignored files and a folder of another project inside it go with it**. The `worktree:archive` hooks run first, and a failed hook does not stop the removal. Then the project scripts that run in it stop. After the removal its open terminals close, and a queued Git job for it fails. If Git refuses or cannot answer, for example because the worktree is locked, its link is damaged or the project folder is gone, the host deletes the managed folder and keeps the branch. Right before this deletion the host checks the exact managed path. A folder behind a link or outside the managed location is never deleted, and the worktree only leaves the project. The same applies to a worktree added from disk. A branch with unmerged commits always stays. If the deletion fails, the worktree stays registered. Review the returned `warnings`.

The private `root/workspace` directory contains a stable lock, a versioned `index.json`, immutable `events-<uuid>.json` segments and a temporary `cleanup.json` journal. Writers reload under the lock, stage new files, sync them, then atomically replace and sync the index. Recovery compares the journal with the surviving index and removes only unused managed files. Log reads check checksums, sequence order, session ownership and turn counts. Showing a thread with a damaged log file reports the error and changes nothing. When a new turn needs that history, the host calls `workspace.set_damage_aside(root, thread)`. It renames each unreadable file to `events-<uuid>.corrupt-<ms>.json`, keeps the readable turns around it, and never reuses the lost sequence numbers. If the gap would split a turn, the rest of that log moves aside too. A missing file, a link and a running thread are refused. Cleanup never collects the renamed files. Group-memory cleanup uses a persisted retry record. Workspace-owned attachments use the shared `root/threads/<threadId>/<uuid.ext>` layout.

The store implements local placement with its own on-disk format. It does not load the TypeScript database directly. Polling refreshes checkout and job metadata. A host process supplies live pushes, model execution, provider history, group-dependent features and scheduling. Forking copies available UUID-named attachments referenced by retained turns. Other packages own artifact sidecars, bundles, Git execution, bot configuration and long-term memory.

The upstream mapping is `packages/protocol/src/host-api/{ipc,inputs,types,panes,workspace-delta}.ts` and `packages/protocol/src/index.ts` for wire shapes. Host behavior follows `packages/host/src/handlers/thread-handlers.ts`, `views/workspace.ts`, `stores/workspace` and `threads/{sidebar-order,thread-recovery,fork}.ts` in the pinned Werk checkout.

## Verification

From the repository root with the local verification helper available, run the scoped checks and tests in an isolated shard.

```sh
EXTRA_PKGS=gitops .local/verify workspace check packages/workspace
EXTRA_PKGS=gitops .local/verify workspace lint packages/workspace
BLOOD_NO_VERDICT_CACHE=1 EXTRA_PKGS=gitops .local/verify workspace test packages/workspace --engine native --release
```

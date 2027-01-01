# Knowledge

Blood 0.0.25 implementation of local long-term memory, project instructions, skill discovery and learned skills. The package uses `bw`, the Blood standard library and the workspace's pinned Blood `regex` package. The embedding host supplies the active checkout, trusted policy, approved decisions, runtime services and events. No daemon, automatic sync, scheduling, external classifier or model connection starts here.

## Host interface

Paths are absolute. `root` is the private app data directory. `cwd` is the checkout the host resolved for the request. An observed `projectId` associates that checkout with its persistent project. A first project memory write can establish the association. Until then the normalized checkout path serves as a fallback, with a digest for long paths. Checkouts mapped to the same project share learned skills. The package has no dependency on the workspace store.

The host RPC functions have no `fails` clause. Except for the raw helpers in the last three rows, results are JSON strings in the shared envelope `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}`. In the signatures below, the arguments are `str` except for `ephemeral` and `approved`, which are `bool`. Only test and main entry points provide `std.sys.Host`.

| Function | Success value | Services needed from `std.sys` |
| --- | --- | --- |
| `call(name, args, root, cwd)` | IPC result, including `null` for void operations | Fs, Env, Clock, Process, Random |
| `call_scanned(name, args, root, cwd, secrets)` | IPC with host-supplied protected values checked on memory writes | Fs, Env, Clock, Process, Random |
| `context(root, cwd, prompt, skills_dir, selection, ephemeral)` | `{rules, memory, skills}` with effective names, descriptions, scopes, files, locations and `required` | Fs, Env, Clock |
| `load_skill(root, cwd, skills_dir, selection, ephemeral, name)` | JSON string containing instructions, supporting file names and any local notes | Fs, Env, Clock |
| `load_skill_file(root, cwd, skills_dir, selection, ephemeral, name, file)` | JSON string containing a relative supporting file, or instructions for an empty file argument | Fs, Env, Clock |
| `list_session_skills(session, project, cached)` | Skills, sources and problems from explicit roots and an optional authorized MCP snapshot | Fs, Env |
| `open_session_skill(session, project, file, action, cached)` | Opens or reveals only a listed local document, rejecting MCP URIs | Fs, Env, Process |
| `global_skill_dirs(root, home)` | Canonical directories for enabled global skills, excluding protected parent folders and linked manifests | Fs, Env |
| `skills_for_session(session)` | Active tool descriptions and skill context, refreshed from the catalog | Fs, Env, RemoteSkills |
| `run_load_skill(mut session, input, approval_scope)` | Raw tool response containing `ok`, `output` and `summary` | Fs, Env, RemoteSkills |
| `run_skill(mut session, input, policy, approved)` | Raw learned-skill tool result, including the resolved name in its summary | Fs, Env, Clock, Random |
| `learned_skills(session, tracked)`, `learned_version(session, name)` | Sorted names or the live document version, zero for missing documents | Fs |
| `restore_learned(session, name, version)` | User-selected version restore with user attribution | Fs, Env, Clock, Random |
| `skill_event(mut watch, session, event)` | Records skill activity from a trusted thread event and returns `null` | Fs, Clock |
| `skill_runs(session, name)`, `skill_evals(session, name)` | Ordered usage records or evaluation cases | Fs |
| `log_skill_run(session, name, run)`, `add_skill_eval(session, name, item)` | Saves an individual usage record or evaluation case | Fs |
| `observe(root, cwd, thread, events)` | `{observed, saved, proposed}` | Fs, Env, Clock, Random |
| `observe_records(root, cwd, thread, events, skills, secrets)` | The same record without new memories or suggestions. Uses of skills are kept if `skills` is set, whatever the watch says | Fs, Env, Clock, Random |
| `run_observer(messages, input)` | Observation log, covered message count, reflection status, durable candidates and usage | Fs, Clock, host-provided `MemoryModel` |
| `run_memory_turn(mut session, turn)` | Turn status, answer, usage, duration and optional error | `SessionDriver`, `SessionObserver`, `ObservationFiles` |
| `recall(root, cwd, thread, request_json)` | `{text, entries, last}` | Fs, Clock |
| `memory(root, cwd, thread, input, policy, approved)` | Tool result as a JSON string | Fs, Clock, Random |
| `memory_scanned(root, cwd, thread, input, policy, approved, secrets)` | The same tool with host-supplied protected values | Fs, Clock, Random |
| `memory_outcome(root, cwd, thread, input, policy, secrets, place_known)` | The same tool for a host that asks the person itself: a change is saved at once, and one for a named project returns the id of its suggestion in `meta`. Without `place_known`, a read leaves every named project out | Fs, Clock, Random |
| `memory_change_scope(root, input)` | Scope that an agent's call would change, or `null` for a read or an unknown entry | Fs, Clock |
| `check_memory_change(root, cwd, thread, input)` | `null`, or an error when an update or a removal names an entry that the thread cannot change, an update has no new content or a new memory names an entry | Fs, Clock |
| `memory_changes(root, query)` | Newest revisions first with optional scopes, actor, since and limit | Fs, Clock |
| `import_legacy_memory(root, legacy, remotes, secrets)` | Imported, moved and rejected counts or `null` when already imported or unavailable | Fs, Clock, Random |
| `move_repo_memory(root, workspace)` | Counts of moved entries and placed remotes | Fs, Clock |
| `missing_memory_code(workspace, scope, entries)` | Missing backticked symbols and paths keyed by entry id | Fs, Process |
| `skill(root, cwd, thread, input, policy, approved)` | Tool result as a JSON string | Fs, Env, Clock, Random |
| `skill_pass(root, cwd, input, policy, approved)` | Maintenance preview or the applied operation | Fs, Env, Clock, Random |
| `maintain_skills(session, options)` | Results of one authorized skill review, including changes, log, calls and usage | Fs, Clock, Random, MemoryModel |
| `take_reply(root, thread, request_id)` | Matching one-shot question response or `null` | Fs, Clock |
| `group_impact(root, project_id, group_id)` | `{memories, revision}` across all active records, independent of the search limit | Fs, Clock |
| `delete_group_memory(root, project_id, group_id)` | Number of entries removed, including stale or expired entries | Fs, Clock |
| `cleanup_deleted_groups(root, workspace, removed)` | Removed entry count, with durable retry on failure | Fs, Clock |
| `thread_memory_scopes(workspace, project, thread)` | Project, additional scopes and optional current named group | None |
| `follow_named_projects(root, workspace)` | `null` after following the groups and the place of every known conversation, without changing its turns | Fs, Clock |
| `changes_named_project(root, cwd, thread, input)` | Whether a tool call changes the memory of the named project, which has its own approval | Fs, Clock |
| `involves_named_project(root, input)` | Whether the recorded named projects can matter to a memory tool call | Fs, Clock |
| `recorded_group(root, cwd, thread)` | The named project that memory last recorded for a conversation, or an empty string | Fs, Clock |
| `suggests_named_project(root, id)` | Whether a suggestion is for a named project's memory | Fs, Clock |
| `thread_memory_context(root, cwd, thread)` | Rendered index including the thread's current named group | Fs, Clock |
| `named_memory(root, cwd, thread, input, policy, ask_first, secrets)` | Group write result with approval decision, output and optional card id | Fs, Clock, Random |
| `memory_model(thread, choices)` | A one-shot model descriptor or `null` | None |
| `small_models(thread, models)` | Raw `Vec<str>` of the enabled small models that can do the memory work of a larger one, same provider first | None |
| `memory_calls(root)` | Recent model calls in completion order | Fs |
| `evaluate_skill_cases(scratch, episodes, input)` | Offline lesson prompts, probe prompts, a storage check or an answer score | Fs, Env, Clock, Random |
| `evaluate_classifier(root, input)` | Label mismatches, cue and topic coverage, and token usage | Fs, Clock, host-provided `MemoryModel` |
| `classify_candidates(root, input)` | Ordered labels and token usage | Fs, Clock, host-provided `MemoryModel` |
| `review_project_threads(root, input)` | Suggested facts and reversals for one batch | Fs, Clock, host-provided `MemoryModel` |
| `project_discovery(root, name, args)` | Discovery IPC against the host's current workspace and UI event streams | Fs, Clock, Random, `ProjectHistory` and `ProjectReviewer` |
| `watch_submit(root, settings, input)` | One decision per candidate, in caller order | Fs, Clock, Random, host-provided `MemoryModel` |
| `watch_submit_parallel(root, settings, input)` | Ordered decisions with concurrent label batches | Fs, Clock, Random, Tasks, `MemoryModel` |
| `watch_agent(root, settings, input)` | A single write decision or `null` when the tool retains control | Fs, Clock, Random, host-provided `MemoryModel` |
| `watch_event(mut watch, root, settings, thread, event)` | Next review deadline and decisions for one live thread | Fs, Clock, Random, host-provided `MemoryModel` |
| `watch_replay(root, settings, threads)` | Decisions made by replaying saved events and flushing each pending review | Fs, Clock, Random, host-provided `MemoryModel` |
| `watch_cleanup(root, settings)` | Counts of checked, proposed and skipped changes | Fs, Clock, Random, host-provided `MemoryModel` |
| `watch_cleanup_parallel(root, settings)` | Cleanup counts with concurrent label batches | Fs, Clock, Random, Tasks, `MemoryModel` |
| `watch_state(root)` | Private audit records, pending evidence, usage and per-entry tallies | Fs, Clock, Random |
| `memory_reads(root)` | Local read counts and last-read timestamps by entry id | Fs |
| `note_memory_reads(root, ids)` | Record a `Vec<str>` of entry ids read through the host archive | Fs, Clock |
| `memory_stats(root, scopes, since)` | Revision and entry counts for scope objects since a timestamp in milliseconds (`u64`) | Fs, Clock |
| `memory_snapshot(root)` | Numeric totals by status, scope kind and creator | Fs, Clock |
| `methods()` | Raw `Vec<str>` of registered RPC names | None |
| `definitions(policy)` | Raw JSON array of OpenAI chat function descriptors | None |
| `requires_approval(name, input, policy)` and `clean_text(s)` | Raw boolean and redacted plain string, respectively | None |

### Protected writes and optional telemetry

The two scanned variants take a final `Vec<str>` of protected values for this request. The host supplies these separately from the user's input. The values are excluded from snapshots. They are checked when writing memory fields, approving pending proposals and restoring revisions. `skill_scanned` checks the text that a learned skill, its files or its notes receive. `screens_saved_keys(name, input)` tells the host which tool calls need the values, so that it reads them only then. Use the regular calls when no additional values need screening.

`memory_with_usage` and `call_with_usage` take the same parameters as their scanned counterparts and require the host service `MemoryTelemetry.track(record)`. The tool reports the operation, scope kind and search counts. The IPC wrapper reports success for manual changes, decisions and cleanup. No host telemetry service is used by the default calls.

Local `memory` calls record reads for a topic open or a search with a query, including linked entries. Browsing unfiltered memory leaves counts unchanged. Only ids, counts and timestamps are stored in `memory-reads.json`. A damaged count file is left in place and never blocks a search or review. `dream` uses the local counts when choosing what to verify and labels entries with their read frequency. Counts supplied in `DreamRequest.reads` override matching ids for that run.

`memory_stats` includes the first 500 entries across the first ten requested scopes, with up to 500 matching revisions and all pending proposals in the requested scopes. `memory_snapshot` pages over every scope with active, unexpired memory, counting up to 500 entries per group of ten scopes. Both keep pinned entries first.

### Named projects

For a host with its own workspace index, pass `projectsOn`, a `projects` array with ids, `memoryOff` and groups, and a `threads` array with ids, `projectId` and optional `workspaceGroupId` or `worktreeId`. Groups carry `id`, `name` and `worktreeIds`. Pass the live workspace to `follow_named_projects` before a prompt, a recall that `recall_matters` reports, a memory tool call, the list of suggestions and an answer to a card. Membership is then the current one in each of them, as in Werk. Before the first turn of a conversation has a record, `recall` takes its `place` with `projectId` and `groupId`. When the workspace cannot be read, pass `placeUnknown` to `recall`, a false `place_known` to `memory_outcome` and no `groupId` to `session_context`: each then leaves every named project out. Worktree membership takes priority. The current group and name apply to context, searches, new writes, learned rows and stale checks. Missing threads lose group access.

Setting `memoryOff` on a workspace hides its context and disables thread tools, observations and model-assisted watch for that workspace. Re-enabling memory restores access to existing entries. Settings and manual management calls remain available. Turning off `projectsOn` alone leaves ordinary workspace and user memory available.

Call `named_memory` only for group changes. The host may include a positive `typedTurn` on the active thread during a user-started turn and must clear it when the turn ends. The tool cannot supply it. The alternative incremental `observe` path uses the `typed` flag at turn start. A new fact from that turn is saved unless the host sets `ask_first` to true. The policy does not change this. Edits, removals and other additions receive a nonblocking inbox card. Check the nested tool result's `ok` for earlier dismissals and `meta.memoryProposal.id` for a card. The `secrets` vector supplies additional protected values.

The workspace package already journals group deletion and retries `delete_group_memory`. A standalone host can instead call `cleanup_deleted_groups` with its complete current projects and groups and an array of deleted group scopes, then pass an empty array at startup to retry. Existing groups are protected.

### Import and source checks

Pass an explicitly chosen earlier data directory to `import_legacy_memory` with a JSON array of current checkout `path` and `remote` pairs, plus the same protected values as for scanned writes. It reads the old memory, workspace and watch JSON files without modifying them. Each directory is marked once by its path digest. Invalid individual entries and duplicates are skipped. Moved entries keep their dates and receive a revision. Rejected text is retained as a digest.

Run `move_repo_memory` before starting skill edits. Supply `projects` with id, name and sources containing `repo.remote`, and an optional `threads` lookup from thread id to project id. The current checkout takes precedence over votes from entry sources. A skill move preserves existing destination files, leaving conflicts in their original folder. It reads the local Blood skills layout. File moves and the memory snapshot are separate operations, so an interrupted migration should be run again.

`missing_memory_code` takes host-approved project or group metadata, including folder sources with absolute paths, plus an array of entries with id, text and optional details. It uses the local Git index with fetching disabled. Checks are bounded to sixty distinct names. A failed search leaves that name unmarked.

### Checking and tidying long-term memory

`dream(root, request)` reviews one scope with the host's `MemoryModel` and `ProjectHistory` services. Supply a `DreamRequest` with a scope and run id. It considers up to 300 current entries by default. It chooses up to eight source checks by age, type of evidence and read count. Set `transcripts` to enable authorized transcript reads and provide any recent thread ids in `recent`. Use `reads` for entry read counts and `gone` for a host-computed map of missing code names. With no map the review checks the approved local Git indexes.

The model can cite a file only when it was readable under the workspace's folder sources. A thread must still be readable after loading and before committing changes. Only sources shown in this run qualify for checks. `parse_dream(text, entries, context)` exposes the line parser separately for inspection. The model response is treated as untrusted input.

Filing, retrieval cues and checks can be recorded directly. A user profile requires at least five other entries. Project rewordings must keep most of the original words to apply directly. A named project's list stays flat and a pinned entry's wording always needs approval. Other changes to meaning, including merges and stale marks, go to the inbox with a limit of ten proposals per pass. Keep `apply_user_scope` off unless the host has authorization to update the user's own entries directly. The result includes counts of checks, applied changes and proposals, plus token usage.

Use `call_with_maintenance(name, args, root, cwd, options)` to route `memoryCleanup` through the model. Use `tidy_memory_parallel(root, args, options)` with `std.tasks.Tasks` and a concurrent model adapter to label up to three batches of saved rules at once. The ordinary `call` path keeps its local cleanup behavior. BloodyWerk's programs never reach that local path: the [host](../host/memory_upkeep.blood) sends each tidy and each thread review that the user starts to these functions, with the model that [`memory_connection`](../host/memory_model.blood) chooses. A named-project request only reviews that group's entries. A workspace request reviews the user's memory, the workspace, its populated and enabled groups, and known systems, then checks saved rules unless `check_saved_rules` is disabled. It also works when the workspace's memory is off, because the user asked for it. It then leaves out the named projects, and the host leaves out the skill pass. Set `available` to false when there is no model. The size rules then still run and every other entry counts as skipped. The same happens if a model review fails. Cancellation fails the request.

`dream_if_due(root, scopes, options)` is an optional host-driven daily check. Manual cleanup leaves the daily timestamp untouched. A nonblocking OS lock prevents overlapping passes on the same data directory and releases when the owner exits. A live process holding the lock keeps the lease until it returns. A claim saved by an older app counts until it expires or, on macOS and Linux, until the process that saved it has exited. The host owns scheduling and cancellation. BloodyWerk does not call `dream_if_due`, because Werk never runs its daily check either.

### Host-provided memory models

The optional `MemoryModel` service lets the host supply `generate(request)`, `cancelled()` and `on_call(record)`. The host owns the connection, enforces the requested timeout and stops in-flight work on cancellation. Requests include a prompt, system instructions, a schema name, output limit and no tools. Return JSON with `text`, optional `model`, `finishReason`, `usage` with `inputTokens` and `outputTokens`, or an `error`. A nonempty root enables a separate best-effort call log. It records counts, timings, model id and a bounded error, excluding prompts and responses. The host should keep sensitive content out of diagnostic messages.

`memory_model` takes descriptors with `id`, `providerId` and `modelId`. Settings can supply `observerModel`, `smallModel`, `providerSmall`, `catalog` and enabled `models`. The host marks connected choices with `connected` and failed resolutions with `unavailable`. On a subscription, an automatic replacement must be an enabled model with the same `credentialId` and provider. An optional `subscriptionModelIds` array further limits it to the account’s advertised wire model IDs. A `providerSmall` override can keep the current model. Keep credentials in the host.

Classification takes `items` with scope, text and optional source in `from`, plus optional `project`, `topics` and `memory` rows with id and text. Provide `std.tasks.Tasks` and a concurrent model adapter for `classify_candidates_parallel(root, input)`. It runs up to three batches of twelve at once. Each failed batch can retry once as two parallel halves. `classify_candidates` and the default watch methods use the serial path for hosts with single-call adapters. Both return labels in statement order and fail the whole operation if a retry fails. Review takes pre-screened `threads` with id, title and text in chronological order, `known` strings, `noted` rows with id and text, and a `max` fact count. Neither method can modify the memory store.

The optional `project_discovery` dispatcher accepts the same four discovery names and argument arrays as `call`. Provide `ProjectHistory` with a current membership snapshot from `workspace()`, UI events from `thread_events(id)`, extra protected values from `secret_values()`, model readiness from `review_available(project)`, and handlers for `abort_review(token)` and `push(name, data)`. Use `DiscoveryModel` as the `ProjectReviewer` layer with a `MemoryModel` service. The host should stop the generation matching the request's `runId` when asked to abort. If the review runs in another process, `discovery_stopped(root, args, token)` tells it during a model call that the review was cancelled or replaced.

Discovery considers at most 90 visible threads to find up to 30 answered conversations. It sends at most 6,000 characters per thread and 24,000 per call, using aliases in chronological order. It returns up to 20 candidates newest first. A later batch can mark a reversal even after reaching the limit. Neither review nor closing a review saves a candidate. Confirming selections checks current membership again. Route all four methods through the same dispatcher for consistent cancellation and access checks.

### Model-assisted watch

The host supplies trusted `settings` separately from candidate data. Supply the active `project` scope object, the owning workspace `projectId` for repository scopes, optional `alsoRead` project or repo scopes, `mode` (`on`, `shadow`, `off`), `memoryOn`, `agentSavesFreely`, optional saved permission `rules` and any additional `secrets` to screen. Keep this interface private to the host. A candidate specifies `source`, `threadId`, `scope`, `text`, `confidence` and `reason` and may include `projectId`, `system`, `from`, `turn`, `details`, `artifact`, `topic` and `entryId`. Pass an array to `watch_submit` or one candidate to `watch_agent`. Neither accepts a candidate-provided classifier label.

The workspace id lets cleanup and review enforce the saved workspace opt-out before any thread has been indexed. A candidate with a different project id is rejected.

The watch groups model calls by thread and releases the store lock before each batch. It rechecks pending changes, entries and budgets before admitting anything. Classification failure leaves eligible facts for review. Cancellation aborts the batch. Shadow mode records decisions and call usage without creating entries, proposals or new evidence. The optional model-assisted watch retains safe candidate text in its private ledger so a classifier can compare a later rewording. The default local observer continues to retain only digests of unconfirmed guesses. Avoid submitting the same suggestion through both paths.

`watch_submit_parallel` and `watch_cleanup_parallel` need a model adapter that accepts concurrent calls. They use the same rules and commit order as the serial methods. The ledger records one call per successful classification group, summing its token usage across batches. Cleanup checks the first 200 active entries across the user, current project and outside systems. Pinned entries, the profile and pending changes occupy space in that page but stay untouched. Older duplicates take precedence. Changes always require review. A failed label request still allows size checks. A failed idle review leaves later threads eligible for review.

Use a fresh `LiveWatch {}` for each thread. Feed events to `watch_event` in order. Schedule an empty event at the returned `dueAt` in epoch milliseconds, replacing any previous timer. A zero cancels it. A redirection schedules a review after 30 seconds of quiet. Two completed turns schedule one after ten minutes. Drop the instance when stopping. The transient review transcript can contain excerpts of tool output. Keep it in memory. For offline replay, pass `watch_replay` an array of objects with `id` and `events`. The event APIs ignore ephemeral, memory-off and one-shot work.

### IPC methods

`args` contains exactly one JSON array. Requests with duplicate object member names are rejected, including keys that decode to the same string. Arguments below are in array order. The wire definitions come from Werk's `packages/protocol/src/host-api/ipc.ts`, `long-term-memory.ts` and `skills.ts`. Names are case sensitive. Unknown methods produce `Unknown method`. Transport notifications such as `memoryChanged` belong to the host.

| Method | Arguments | Result |
| --- | --- | --- |
| `memoryFind` | `[query]` | Matching records. Supply 1–10 `scopes`, optional `text`, `all`, `visibilities` and `limit` up to 500 |
| `memoryScopes` | `[]` | Active counts grouped by scope |
| `memoryProposals` | `[]` or `[scopes]` | Pending cards, optionally filtered by scope |
| `memoryProposal` | `[id]` | Card with optional current text and staleness reason, or `null` |
| `memoryApprove` | `[id]` or `[id, revisedChange]` | Applied entry or `null` after removal |
| `memoryReject` | `[id]` | `null` |
| `memoryApply` | `[scope, change]` or `[scope, change, "thread:t1"]` | Direct user edit with source and revision, or `null` after removal |
| `memoryHistory` | `[entryId]` | Revision records with before and after values |
| `memoryRevert` and `memoryUndo` | `[entryId, version]` | Restore that revision's after or before value, respectively. Undoing an add removes it |
| `memoryLearned` | `[threadId]` | Latest text changes made by the thread, with current version flags |
| `memoryNotRelevant` | `[threadId, entryId]` | `null` after recording negative relevance feedback |
| `memoryThreadNotes` | `[threadId]` | Saved observer notes and recent turn summaries, or `null` |
| `memoryCleanup` | `[projectId]` or `[projectId, groupId]` | `{checked, proposed, skipped, tidied}` |
| `discoverProjectMemory` and `cancelProjectDiscovery` | `[projectId, groupId]` | Candidates, thread count and optional cancellation/truncation flags, or `null` to cancel |
| `saveDiscoveredMemory` and `dismissDiscoveredMemory` | `[projectId, groupId, [{threadId, text}]]` | `{saved, skipped}` or `{dismissed}` |
| `replyProjectQuestions` | `[projectId, groupId, [{threadId, requestId}], text]` | Per-thread acceptance or error. The live host consumes accepted answers with `take_reply` |
| `skills` | `[{}]` or `[{projectId, worktreeId?, threadId?}]` | Settings view with every discovered copy, problems and searched folders |
| `openSkill` | `[{file, action, projectId?, worktreeId?}]` | `null` if the OS accepts `open` or `reveal` for a listed document |
| `skillSources` | `[]` | Configured and detected sources |
| `inspectSkillRepo` | `[{url}]` | Fresh repository inspection with normalized address, plugin and skill summaries |
| `addSkillSource` | `[{kind:"folder", path, name?, detected?}]` or `[{kind:"git", url, name?, enabledPlugins?}]` | Updated sources view |
| `updateSkillSource` | `[{id, enabled?, enabledPlugins?}]` | Updated sources view |
| `removeSkillSource` and `dismissDetectedSkillSource` | `[id]` | Updated sources view |
| `syncSkillSource` | `[]` for enabled repositories or `[id]` for one repository | Updated view. Inspect the individual source's `error` for a failed fetch |

For example, these are complete argument arrays for `memoryApply` and a subsequent `memoryFind`.

```json
[
  {"kind":"project","projectId":"p"},
  {"kind":"add","fields":{"text":"Run the package tests before committing","confidence":"observed","topic":"testing","when":["commit"]}}
]
```

```json
[{"scopes":[{"kind":"project","projectId":"p"}],"text":"package tests","limit":10}]
```

The store accepts user, project, named group, repo, system, team and org scopes. Tool reads and edits use the active project, its observed named group, the user's own records and shared system records. The host remains responsible for authenticated project selection and any organization-level access policy. Explicit `memoryFind` honors caller-supplied visibility filters. A named group's entries stay in a single topic. The workspace may call `delete_group_memory` **after** it has confirmed and committed the deletion. It also clears that group's revisions, proposals, dismissals and relevance feedback, detaches its thread records, and refuses the default group. Cleanup may safely be retried.

### Session history and resuming

For the Observer's duplicate check, decode the successful string result of `long_term_for_observer(root, cwd, thread)` into `ObserverInput.long_term`. It looks up current membership, reads up to 200 entries each from the user, workspace and current named project in that order, and renders a 2,000-character index. Rebuild it after membership changes. Use an empty value for child and transient sessions.

Pass the uncovered messages to `run_observer` with an `ObserverInput`. Set `previous` to the saved observation, `prior_turns` to the count before this batch and `context_window` to the Observer's capacity. `memory_limits(config)` returns raw JSON with the reasoning allowance and optional output cap. Set `reflect_above` and `reflect_to` in tokens to enable shortening. Each observation can rewrite one older portion of the log. Preserve the returned `reflecting` cursor for the next call. A failure after completed batches leaves a usable log. Advance by the returned `count` only. Use `skip_durable` to suppress long-term input and output, or `compaction_only` to also disable references to history tools.

Streaming hosts can provide `StreamMemory` over a `MemoryStream` service. Return a handle from `open`, JSON events carrying a string `delta` from `next_chunk`, then an event with `finishReason` and `usage`. Honor the supplied millisecond read deadline, returning `{"timeout":true}` on expiry. The layer closes handles on success, cancellation, timeout and malformed input. The Observer allows continuous output past the initial read deadline. The Reflector also has a total time budget.

Hosts running their own one-shot inference can use `observer_instructions(input, false)` and `observer_prompt(previous, messages, offset, input)` for the system and user text. Pass the prior log or JSON `null`, the new reply text, its usage JSON and the working-set token cap to `append_observer_reply`. The returned envelope contains the cleaned and extended log with its updated hints, token count and fresh durable candidates. Apply the session's durable-write policy and set message coverage, timestamps and file snapshots separately.

Pass ordered JSON model messages to `model_view`. Use `with_observation` on the last covered message and `with_resume` with `{from, observation, changed}` on the resuming turn. Indices are zero-based. Check a proposed boundary with `resume_from`. A saved observation is valid after a tool result or before a new user turn. The resulting prompt includes later messages verbatim and can reference an earlier identical, explicitly read-only result visible in that same prompt. Keep the original messages for `read_history`. Use `without_compaction` when creating a child transcript.

The host supplies an `ObservationFiles` adapter for tool-specific input parsing and sandboxed reads. `WorkspaceFiles(root)` handles standard local file operations. `NoObservationFiles` skips tool hooks and reports every file as missing. `touched_files` keeps the latest 40 paths. Snapshot them with `hash_files` before inference, then call `changed_files` on resume.

Use `with_script_steps` before saving the result of a script. It only attaches file or command subjects already visible in the input or returned output. Intermediate command output is excluded. `coding_ledger` reduces trusted tool calls and their results, and `render_coding_ledger` formats the recent paths and command status for a resume. It returns `.None` for a history with no coding activity. Treat `providerOptions.rokura` as private host metadata and remove it before sending messages to a model provider.

### Session scheduling

Build a `MemorySession` with `new_memory_session(settings, messages, initial_tokens)`. Pass zero when the provider's last measurement is unknown. The host supplies the thread window, model id, system text, advertised tool names and tool definition size in `MemorySettings`. The nested `observer` config holds the memory model's window, reasoning and output limits, and optional long-term context. Set `enabled` to false to turn off observation, or use `observer.compaction_only` to keep child summaries private.

Call `run_memory_turn` with a `MemoryTurn`. Provide a trusted `SessionDriver` with a millisecond clock, cancellation check and sinks for core events, memory notifications and checkpoint snapshots. Its `respond` callback receives a JSON prompt array, tool names, step and provider options. Return JSON with `text`, optional `calls` of the form `{id,tool,input}`, usage counts and finish reason. For a provider failure return `error` and `statusCode`. The driver must enforce normal permissions in `execute` and return `{ok,output}` with optional script steps. The library strips internal marks from outgoing prompts and rejects unadvertised calls. Operational statuses such as `context-full`, `cancelled` and `failed` appear inside the turn result. An invalid input fails the outer envelope.

Use `InlineObserver` to run inference synchronously. For background observations provide one `QueuedObserver` per session and fork `serve_observations()` in the same scope. Both use the `MemoryModel` service. Call `poll_observations(mut session, false)` on worker completion and when the host clock reaches `session.retry_at`. Pass true to wait for a pending observation. The retry deadline is zero when no retry is scheduled. `retry_observation` retries on demand when idle. Call `take_back` when truncating a turn to invalidate in-flight results. Close the session with `dispose_session`, then signal `ObserverQueue.stop()` before joining the worker. The host should signal cancellation to any outstanding model request on shutdown.

Session observation batches and reflection share a five-minute deadline. The model adapter must honor the remaining `timeoutMs` on each request and stop promptly on cancellation. A late reply cannot advance coverage. A timeout in a later observation batch preserves the earlier completed batches.

The default scheduler starts observing at 20 percent of the window and waits for another 10 percent before the next observation. It prepares summaries at 60 percent during a turn and waits at 80 percent. A fitting tail of recent tool results stays visible across compaction. A full window forces coverage through the last tool result. `session_history` returns the persistable transcript. Use `session_prompt` for the provider-facing view and `next_request_tokens` for the estimated size including tool definitions.

### Memory and skill tools

`input` is a JSON object encoded as a string. `approved` and `policy` are separate, trusted host arguments. The package rejects attempts to set them in the input. Unknown policies fail closed. `read-only` exposes the whole memory tool and only the `history` of skills, and `memory` requires host approval for every change to it. A host that asks the person itself calls `memory_outcome`, as the app does. `ask` requires host approval for every mutation. `auto` asks before memory updates, user-scope writes, removals, learned file writes, skill updates and restores. `yolo` bypasses those interactive approval checks. Independent review gates can still create a pending proposal, for example for unapproved knowledge from a web or MCP source. The host should show that outcome as pending.

| Tool | Actions and example inputs |
| --- | --- |
| `memory` | `{"action":"search","query":"Redis","since":"2026-01-01"}`, `{"action":"open","topic":"testing"}` |
| `memory` | `{"action":"remember","scope":"project","text":"Tests require a local Redis instance","from":"file:README.md"}`. `update` and `forget` use `entry_id` |
| `skill` | `{"action":"create","name":"test-package","description":"Test a package","body":"Run the package test target."}` |
| `skill` | `update` accepts replacement instructions or description. `write_file` and `remove_file` use `file`. `note` takes `text` and can annotate another source's skill. `history`, `delete` and `restore` use a name. Supply `version` to restore and a `reason` for updates, deletions and restores |

Search combines field-weighted BM25-style ranking with final-word prefixes, plurals and a bounded typo match. Search results can include linked entries and matching recent thread excerpts. Opening a topic includes saved artifacts. The context index shows artifact names only. Proposal decisions are single use. An unanswered proposal expires after seven days, and the latest 200 decisions are retained. Metadata-only edits preserve original authorship. Version restoration is itself recorded.

### Approval cards and corrections

Build a trusted `MemoryEditor` with the state root, working directory, thread id and optional watch settings. Set `read_only` to block writes or `ask_first` to require approval for changes outside named projects. Provide `EditorRecall(editor)` for searches and reminders. Additional repositories in `alsoRead` are labelled read-only. An update must target the exact id in a writable scope.

`memory_approval(editor, input)` previews the request and returns a decision and app action. When it asks, obtain user approval before passing the action to `run_memory_write(editor, input, action)`. Keep actions and editor settings out of model-provided input. The tool checks the target, scope and previous text again. Named-project edits use the project inbox and leave the turn free to continue. For other unprompted writes supply `WatchedWrites` with a trusted `MemoryModel`, or implement `MemoryWriteGate`. A decision owns the write. Only a successful null decision delegates it to the local store. A user-approved card bypasses that gate.

Use `watch_recall()` to start a subscription to the readable scopes. On a host file-change event, call `poll_recall(mut subscription, mut provider)` to invalidate cached context when the visible records changed. Stop with `stop_recall(mut subscription)`. Ordinary reminder checks see fresh data even without a subscription.

### Archived conversations and topic search

`search_archive(input)` combines a trusted `RecallSource` and a `ThreadArchive`. The `search` action retrieves matching entries, up to ten readable linked entries, and up to twelve past threads when a query, project or date filter is present. An unavailable thread index leaves the explicit matches intact. The `open` action returns full artifacts for the matching topic after applying the 500-entry cap per group of ten scopes. Both this tool and `read_history(current, input)` return tool records with `ok`, `output` and `summary`.

Supply current messages as a vector of model-message JSON strings. With `thread_id`, the reader first requests a window when listing turns or reading one turn. A host without window support returns JSON `null` and implements the full reader. The host must authorize every read and search. Turn and tool-call reads page at 30,000 UTF-16 units. The regex engine searches one line at a time and rejects unsupported expressions. `history_api(current, action, input, exclude)` returns structured list, read and search results in the usual envelope. Pass the active tool-call id as `exclude` to avoid matching that call in the current thread.

For a local in-memory implementation, initialize `ThreadIndex` with the calling thread id and its visibility tags, then use `index_thread(mut index, metadata, messages)` for each authorized thread. Include `id`, `title`, `updatedAt` in milliseconds, `projectId`, `projectName` and `visibility` in metadata. Provide the resulting `IndexedThreads(index)` layer. When that layer shares its backing memory with the local store, drain `ArchiveReads.read_ids()` after a query and pass those ids to `note_memory_reads(root, ids)`. Visibility defaults to `org`. The index retains full authorized messages in memory, supports paged reads and strips context and reminders from search text. The host owns persistence and must refresh snapshots or revoke records when access changes.

The stored log numbers every user message, including steering messages, and includes any leading messages in turn one. Search, event rows and windowed reads use the same numbering. The Observer separately groups steering messages with the ongoing turn. Archive search supports quoted phrases, exclusions and `OR`. When no visible messages match strictly, the index can fall back to two distinct normalized terms. Long plain queries also need evidence beyond the pieces of one hyphenated name. Title matches remain available in either case.

Local search compares distinct terms per message. At equal coverage it uses the latest turn and chooses a dense snippet within that turn. For strict ties, terms found in replies and supporting messages count before recency. Counts stop at three messages per term. Loose matches consider the whole turn and favor dialogue and literal code identifiers over noisy logs.

For plain queries with at least three terms, the index looks for the same five-word sequence repeated in both a question and its immediate reply. If at least three visible threads in the same project repeat the sequence, its matching terms count as one clue. When all strict results share such boilerplate, loose results can compete with them. Quoted searches, exclusions and alternatives retain the ordinary strict ordering. An unquoted search can also match all its terms in a short title in a different order. PostgreSQL has its own stemming, ranking and database access controls.

### Account archives and memory queries

The native archive is optional. The host chooses an `ArchiveAccount` with a private absolute `root` and an authenticated `account_id`. The local account uses the existing app directory. Each other account uses a subdirectory keyed by its digest. Use the directory returned by `archive_account_root(account)` for memory RPCs on that account.

`migrate_memory_document(root, source, secrets)` upgrades the legacy document at `source/memory/memory.json`. It preserves entry and proposal ids, writer attribution and filing metadata. The records and completion marker are committed together. An error leaves the destination unchanged and permits a retry. The legacy document remains intact for rollback.

Use `write_memory_archive(account, batch)` for a trusted host's thread snapshots and organization events. An `ArchiveThreadWrite` replaces the history starting at `from`, defaulting to zero. Supply `expected_version` to reject a stale edit. Events use `sourceType` and `externalId` as a stable key. Include `title`, `body` and `occurredAt` in milliseconds. Threads default to private visibility and organization events to org visibility. Removing a thread removes its session summary. For old archives, run `backfill_thread_counts(account)` per tenant to fill missing counts and versions.

`normalized_archive_record(json)` returns a repaired JSON body with the upstream thread-log checksum. It preserves escaped backslashes and valid UTF-16 pairs, replaces NULs and unpaired surrogates, and rejects duplicate keys after repair. `archive_event_tail(account, access, id, limit)` returns recent raw events aligned to turn boundaries and the number of omitted completed turns. A single oversized turn is kept whole. Apply host-specific UI projections before displaying raw tool details.

Build a fresh `MemoryArchive {}` with `load_memory_archive(mut archive, account, access)`. The host enforces membership through `ArchiveAccess`. An explicit empty set returns no rows. Omitted visibilities allow all tags for the selected account and are intended for trusted single-user use. A failed refresh empties the snapshot. Rebuild when access changes. Provide `IndexedThreads(archive.threads)` for matching history access. Group memories stay out of the SQL view because the query carries no named-project identity.

`search_events(archive, query)` uses the message's time mark or the latest prior mark, with the thread update time as a fallback. Bounds are inclusive. The local index supports Unicode letters and numbers, `OR`, exclusions and quoted phrases with word positions. If strict search yields no rows, a query without exclusions can fall back to matches on two distinct normalized terms. Broad queries try recent eligible threads first and retain older hits when that window yields none.

`run_memory_sql(archive, sql)` evaluates a read-only SQL subset in Blood. The available relations are `memories`, `events` and `search_events(query, source, since, until, limit)`. Supported forms include projections, comparisons, `LIKE`, `ILIKE`, inner joins, common tables, subqueries, `COUNT(*)`, `GROUP BY`, `UNION ALL`, ordering and pagination. Results include `rows`, `truncated` and `elapsedMs`. At most 100 rows are returned. A simple query evaluates output expressions after ordering and pagination. Grouped projections and sort keys may refer only to grouped columns or aggregates. Common tables and union branches share a 64 MiB budget for projected values. Each projection and set of sort keys has a 32 MiB limit. The interpreter also limits nesting and work and checks elapsed time during evaluation. `run_memory_sql_with_options` accepts a timeout in milliseconds. No query text reaches a server or shell. PostgreSQL-specific syntax, catalog access, server roles and ranking functions are outside this interpreter.

The local foreground host builds a fresh `project_memory_script` projection for each authorized script read. It includes active private user and workspace facts plus the visible, idle local threads in the current group. It excludes the running thread, bots, automation, archived or review threads, remote data and other groups. The host verifies the current lease, workspace membership and log revisions before returning a result. The local interpreter has no direct access to a PostgreSQL account or external data source. The upstream PostgreSQL deployment can query additional sources.

For the read-only `mem` script namespace, register the entries in `memory_script_catalog()` and supply `memory_script_guidance()` to the model. Provide `MemorySqlTelemetry` or `NoMemorySqlTelemetry` and dispatch `query` and `read_history` through `memory_script_tool(archive, name, input)`. Both tools use the same authorized snapshot. A query takes a JSON object containing `sql`. History requires a `thread_id` from that snapshot. Hosts can use `read_memory_history(archive, input)` directly to recheck visibility and copy only the selected turn. The host should parse the query output as JSON and return history output as text. `query_memory(archive, input)` remains available for direct query calls. It records duration, row count, truncation and success. Treat diagnostic messages as private.

### Disposable hosts

For a single account whose workspace should live only for the lifetime of a host, start with `MemoryStorage {}`. Build a new value for each account. The adapter exposes the records, documents, append logs and conversation logs used by the same archive reader. It never opens a data directory.

1. Initialize `storage.workspace` with `seed_backend(mut storage.workspace, seed)` or apply an ordered batch with `write_backend(mut storage.workspace, batch)`. A seed maps collection names to arrays of whole JSON records. A batch maps each collection name to an object with `put`, `delete`, optional `order` and optional `expectedRev`. All expected revisions are checked before any collection changes. A partial ordering keeps the other records in their prior order after the listed ids.
2. Store thread metadata in the `threads` collection. Write each corresponding conversation with `write_thread_data(mut storage.thread_log, id, data)`, where `data` contains `history` and `events` arrays. A standalone journal can be appended, inspected and cleared without changing the conversation version. Recovery fragments never enter the searchable conversation.
3. Use `write_document(mut storage.documents, "memory/memory.json", document)` for a version 2 memory document. Other documents and log streams stay separate. An unreadable document can be moved aside with `set_aside_document`, which preserves its original version.
4. Call `load_backend_archive(mut archive, storage, access, now)` with the host's `ArchiveAccess` and epoch time in milliseconds. It builds a fresh projection for the memory SQL and history tools. Repeat after writes and access changes. A project with `memoryOff` contributes no project entries or threads. Starting from a disabled thread or project blocks all retrieval. A failed refresh clears the previous snapshot.

`load_collection` returns independent records. Use `collection_version` to observe writes and `next_epoch` for a separate change cursor. A thread lease can be acquired or renewed with `acquire_thread_lease(mut storage.thread_log, id, owner, ttl_ms, now)`. At its expiry boundary any owner can acquire it. The host checks `written_elsewhere` before writing, releases the lease when done and uses `release_owner_leases` during shutdown.

### Events, review and recall

`parse_observer_output(text)` separates observations, continuity hints, the working set and durable facts. `latest_observation(messages)` cleans leaked sections and invalidates reflection offsets if the saved text changed. To render long-term memory by scope, call `memory_index(groups, limit, now)`. The index shows topic names, bounded summaries and verification dates. `memory_catalog(mut provider)` adds guidance on search, correction and one-off exceptions when the provider has readable memory.

Pass a JSON array to `observe`. A `turn.started` event can include `text`, `projectId`, `threadTitle`, `groupId` or `workspaceGroupId`, `typed`, `at`, and `runtime` with `policy` and `memoryWatch`. Subsequent events may include `turn.steered`, `assistant.delta`, `turn.replied`, `tool.started`, `tool.finished`, `approval.request`, `approval.resolved`, `thread.updated` and `turn.finished`. Plain user/assistant messages with `role` and `content` are supported. The host should supply monotonically increasing `seq` values when replaying or sending overlapping batches. Without a sequence, an exact retry of the last batch is deduplicated. If supplied, `sessionId` must match `thread`. Once a thread has an explicit `projectId`, a later event cannot move its observations to another project. Send `groupId` as `"default"` or `""` when leaving a named group.

Send an initial event to bind the project before a tool call. Send the pending question event before accepting answers, then the terminal batch to finish review. Only a single direct text or choice question in an unfinished turn can receive a batch reply. The package checks decoded prompts, details and options for sensitive text before saving them. A replaced request, a changed group or an already consumed answer cannot be replayed. `take_reply` returns an `approval.respond` command for the live host. This package cannot resume a process or deliver a message by itself.

```json
[
  {"type":"turn.started","seq":7,"projectId":"p","threadTitle":"Test setup","typed":true,"text":"Remember that tests require a local Redis instance.","runtime":{"policy":"auto","memoryWatch":"on"}},
  {"type":"assistant.delta","seq":8,"text":"Redis is required for integration tests."},
  {"type":"turn.finished","seq":9,"status":"completed"}
]
```

- A batch with `ephemeral`, `oneShot` or `memoryOff` set to `true` on an event or its `runtime` skips persistence. The host should omit observation for disposable and one-shot turns. When it explicitly calls `observe` in an ordinary session, notes and usage metadata persist independently of tool write approval. Automatic long-term additions and proposals are disabled under `ask`, `read-only` and `memoryWatch` set to `off` or `shadow`.
- Notes keep bounded user and assistant excerpts plus summarized tool actions. Raw tool outputs and reasoning events are excluded. The host may provide `memory.observed`, `memory.updated` or `providerOptions.rokura.observation` with observation notes and a `durable` string or array. `memory.reviewed` accepts `facts` with `scope`, `text`, optional `userSaid`, `from`, `details` and filtering labels. These records pass the same local guard checks.
- An explicit, typed request to remember a project fact can save immediately. Other reviewed candidates wait for approval. Guessed habits and file locations need two conversations. Unconfirmed evidence retains digests for up to 45 days. Review checks near-duplicates, earlier rejections, source feedback, one-off requests, size, sensitive data and per-thread, daily and inbox limits.
- `memoryCleanup` files missing topics and cues through reversible revisions. Duplicate, overlong or potentially personal records go to the inbox. A missing file referenced by project evidence can produce a proposal to mark the entry stale. Checks skip ambiguous references, external paths, pinned records and symbolic links. Project discovery uses direct decisions in the latest completed conversations, checks membership again before publishing, and respects cancellation tokens, reversals and dismissals. It examines up to 30 answered conversations and offers up to 20 candidates.
- Standing-rule recall uses `when` values `commit`, `release`, `pr` and `ui-edit`. The initial prompt can trigger the first three. Step checks recognize `run_command`, `bash`, `shell`, `edit_file`, `multi_edit`, `write_file`, `call_tool`, `find_tools`, `mcp__namespace__tool`, `namespace__tool`, pull-request tool names and `run_script`. Script checks prefer recorded `meta.scriptSteps` and otherwise inspect a bounded set of literal calls. They do not execute scripts. Pre-step checks exclude setup commands, file writes and tool discovery. The command scanner omits quoted text and here-documents. Calls to ordinary JavaScript globals and prototype methods do not count as outside systems.
- `recall` takes a JSON object with `moment` equal to `turn`, `pre-step`, `step` or `query`. Optional `text`, `subject`, `calls` and `last` describe the current request. `query` invokes explicit cue, rarity, focus, feedback and place ranking. Automatic moments use only standing rules or the systems being touched. They return up to three turn entries or two step entries. Keep the returned `last` separately for each thread. It contains up to 80 short id and content digest pairs. Pinning preserves suppression. Corrected content or an undo can surface again. The helper never writes the request. To avoid rendering turn reminders twice, a host using this hook for the turn can pass a blank prompt to `context`. `ephemeral:true` or `memoryOff:true` returns no recall before reading state.
- For a trusted list of entries that the caller has already scoped, `recall_memory(entries, RecallInput, now)` returns ranked entries, shared words, score, coverage of the entry and focus of the query. Pass specific places, exclusions, weights, everyday words and the thread subject as needed. `call_triggers(calls, before)` extracts action text, scoped packages, moments and systems. `recall_note(entries)` renders the reminder without reading any files.
- For turn-local suppression create a `RecallProvider` for each thread and provide `FileRecall(root, cwd, thread)` or a trusted `RecallSource`. Use `recall_context` for the stable initial index and `check_recall` for fresh rules. Call it even for an empty turn and pass the latest `last` key on subsequent checks. The file adapter exposes `RecallNotifications.take_ids()` for hosts that need a list of recently recalled ids. A change of membership invalidates the index. A second change during the retry suppresses recall until a later successful read.
- A host can provide `RecallDriver` to coordinate a full `run_recall_turn` or a single `recall_actions` batch with a per-thread `RecallSession`. The driver supplies tool loading, cancellation, events, replies containing `text` or `calls` and the existing tool execution policy. Each call has `id`, `tool` and `input`. Execution returns `ok`, text `output` and optional `summary` and `meta`. All calls in one batch consult the same prior history. The driver must authorize every attempted execution, including retries. Keep disabled or private sessions separate from persistent history.
- Use `MomentWords` or `command_words(known)` with `add_moment` and `everyday_words` to count common words in a session. The host may maintain one `MomentWordStats` per data directory for counts across threads. Call `moment_words(mut stats, root, thread, events, mode, secrets)` with a vector of event JSON strings and trusted protected values. Use `thread` for one saved thread, `live` for incoming events and `filled` after the initial import. With no events, `read` returns the current state and `flush` saves changes at the returned `dueAt` in milliseconds or on shutdown. Writes reject stale snapshots. The file `knowledge/moment-words.json` stores counts and up to 2,000 thread keys. It excludes events with disabled memory, credentials or app-written intent messages. Explicit queries consult saved counts once at least 20 threads have contributed.

```json
{"moment":"pre-step","calls":[{"tool":"run_command","input":{"command":"git commit -m 'Update tests'"}}],"last":""}
```

### Offline recall replay

Use `replay_recall(config, now)` to evaluate an authorized `RecallReplay` snapshot at an explicit time in milliseconds. Provide JSON records for `projects`, `entries` and `threads`. Each thread needs an id, projectId and its ordered events. The optional `tallies` object supplies the per-entry feedback and `calls` supplies model usage records. The function reads no files and makes no model or tool calls.

The default pass replays user messages and steering. Set `app_text` to include app-written messages, `steps` to evaluate tool executions, or `plain` to disable common-word, moment and location hints. Each thread starts with fresh recall history. Pinned entries, core entries and goals already appear in context. The report includes private messages and memory text, so keep it local. It returns ordered `rows`, aggregate counts, the twelve entries seen in the most threads, zero-based sample indices and per-kind call counts, failures, tokens and median times. Set `sample_size` to zero to omit sampling.

### Replaying reflection

`replay_reflection(history, model, saves)` runs the supplied `MemoryModel` against a saved transcript. Pass the model limits as `ObserverInput`. The latest observation supplies the starting log and its covered message count. Each planned save ends at the nearest user message boundary. If the Observer processes only part of that slice, the next save starts at the first uncovered message. The result reports the logs before and after replay, each save's coverage and usage, and any messages still uncovered. The original transcript and on-disk call log stay untouched. The host receives the usual callbacks and can supply recorded replies.

### Skill discovery and sources

The settings list includes every distinct canonical `SKILL.md`. Session lookup takes the last copy of a name in this order.

1. Built-in `canvas` and `prototype`, plus `mod-author` when `WERK_MODS=1`. A real `WERK_APP_SKILLS_DIR` can supply app documents. Built-in default paths are virtual until a user requests `openSkill`.
2. `$HOME/.agents/skills` followed by enabled configured sources.
3. Project-scoped learned skills, then `cwd/.agents/skills`.
4. A trusted staged directory supplied for an ephemeral invocation.

An ephemeral invocation omits learned skills, stored source configuration and long-term memory. A staged directory also hides home skills. The host resolves the directory relative to the invoking checkout before passing it. Omitted or blank `selection` selects all staged directories, `[]` selects none, and `[{"name":"review","required":true}]` selects a named skill. The final duplicate wins. Folder names allow up to 64 lowercase ASCII letters and digits separated by single hyphens. Frontmatter must describe the skill and any supplied name must match its folder. Missing selections, unknown fields, malformed values, invalid names and symlinked staged folders or documents return errors. The model prompt is responsible for communicating `required`. The package rechecks selection and reads the selected documents again on every load. Project instructions combine `AGENTS.md`, `CLAUDE.md` and `.cursorrules` in order and cap their combined body at 20,000 UTF-16 units.

Local sources support Claude and Agents marketplace manifests, `plugins/*`, `.agents/skills`, `skills` and direct folders. A plugin id qualifies its skill names. An exact name wins. An unqualified name may identify one plugin, and an ambiguous name reports the alternatives. Settings detect Claude Code, Codex, Cursor and opencode folders when `HOME` is set. Dismissals persist. Removing a folder source preserves the folder. The built-in global folder cannot be removed.

Only explicit `inspectSkillRepo`, git `addSkillSource` and `syncSkillSource` can invoke `/usr/bin/git`. Public HTTPS, GitHub `owner/repo`, explicit SSH and absolute local paths or `file:///` addresses are supported. URL credentials, unencrypted HTTP, helper transports and unsafe paths are refused. There is no automatic credential or transport fallback. The command uses structured arguments, a private checkout, a 60-second timeout, a replacement environment, disabled hooks, no submodule checkout and no interactive credential prompts. Only an explicit SSH request may use the user's SSH agent and already trusted hosts. The helper never returns git output. A successful inspection can be reused for 15 minutes. Successful sync publishes a fresh checkout by atomically replacing the configuration. A failed fetch keeps the preceding checkout available. Reading context, listing skills, opening a document or reading a supporting file performs no sync.

For a desktop list, supply a `CachedMcpSkills` snapshot bound to the same profile root, project, and thread. A missing server filter includes the approved cached rows. An empty filter includes none. Local entries win exact name conflicts. An ephemeral session or a mismatched binding ignores the snapshot. Listing never fetches skill contents or grants permission to load one.

GitHub inspection can return an `sshFallback` address for display. Switching to it requires a new explicit SSH request. Resolve `global_skill_dirs` again after adding, disabling, refreshing or removing a source. Directory paths can change when a new snapshot is published.

`openSkill` delegates a listed regular `SKILL.md` to macOS `open` or Linux `xdg-open`. On Linux, reveal opens the parent directory. Unsupported platforms and rejected OS requests return errors. Loading a skill never launches a desktop program.

For explicit session roots, pass a `SkillSession` with the trusted app, home and project directories. Set `global_enabled` independently of `ephemeral` to select home skills. Use the `LocalSkills` layer for local-only access. The optional `RemoteSkills` service supplies MCP skill summaries, verified instructions, supporting files, live approval policy and cancellation. A local name takes precedence over a remote name. Read usage events with `take_skill_events`.

Create a fresh session per conversation and use a separate approval scope for each child agent. The host must bind each approval key to the server, resource and content version, enforce resource limits, and check `skill_approved(access, key)` before reading a remote supporting file. Only loading instructions can remember consent. File reads alone do not grant it.

### Learned-skill maintenance

Learned skills are local to a mapped project. A repository skill can shadow a learned one. The tool refuses to modify the repository copy and a note on an external skill stays in local metadata. Supporting files must be safe relative paths with no hidden or symbolic-link components. Instructions have a 20,000-character limit. A skill may have up to 40 supporting files of at most 1 MB apiece. Each project may have up to 50 learned skills. Notes retain up to 8,000 characters. Metadata retains 100 changes, 200 uses and 20 evaluation cases per skill.

Successful `load_skill` calls are counted once per skill and turn. A completed turn counts as `used`. Steering or a cancellation without withdrawal counts as `corrected`. Failed or withdrawn turns supply no positive signal. A recorded correction can mark the skill as changed. Redacted task or steering text cannot become an evaluation case. This history supports later review.

Set `SkillSession.learned_scope` to the trusted project or repository scope and `thread` to the active thread ID. Supply protected values in `secrets`. An ephemeral session has no learned store. A second checkout can share a repository scope. Requests through `run_skill` use the same approval policy as `skill`. Only an explicit user choice should call `restore_learned`.

Feed live events to a `SkillWatch` with `skill_event`, or use the existing batch observer for the same turns. Choose one recorder per turn to avoid counting a use twice. The live watch keeps at most 30 unfinished threads and captures the version at the first successful load in each turn. It discards a pending turn if its store disappears or changes. The host should send the current session on every event. Usage and cases contain thread IDs and may include excerpts of the request and steering. Keep this data private.

For a host-authorized model review call `maintain_skills` with `SkillMaintenance`. Supply a run ID and the other visible skills as name and description pairs. Set `memory` only when the scope can receive inferred facts and replace entries with a procedure. The `count_only` setting retires inactive skills without asking the model to revise or create any. To run this after memory cleanup, populate `DreamOptions.skills` for the authorized scope keys only. This option is empty by default.

A pass considers at most five annotated skills. The model sees the procedure and its notes first. A proposed revision must get one non-regressing verdict for each of up to eight recent tasks. The comparison excludes steering text and prior outcomes. Independent facts can move to memory even if the revision is declined. A new procedure requires at least five eligible entries to inspect and three distinct current sources. The store rechecks revisions under a lock before writing. It keeps the procedure and related changes together if saving a supporting file or the memory snapshot fails.

The separate `skill_pass` interface lets a host preview, inspect and authorize individual operations.

- `{"action":"preview"}` reads the active catalog, lists retirement candidates after 60 days of inactivity, and offers up to five annotated learned skills for review. Each review includes a content key and up to eight recent safe examples. With at least five eligible project facts, the preview also lists current facts with id and version.
- Every change needs `runId`, `name` and `reason`. Only a trusted approval or a `yolo` policy allows changes. `read-only` always blocks them. Each request changes one skill.
- `retire` requires a matching preview `key` and rechecks inactivity. Its revision and supporting files remain recoverable with `skill` and `restore`.
- `improve` requires the preview `key`. It can replace `description`, `body` and `notes`, or move up to three safe `facts` into project memory. Changes to instructions require one distinct `{"case":1,"verdict":"same"}` or `better` result for each example. A missing or worse verdict blocks the update. The host supplies the judgments.
- `create` accepts `description`, `body` and `entries` containing at least three distinct current `{id,version}` references from the preview. Eligible saved artifacts transfer to supporting files. The source records receive undoable stale revisions. Conflicting filenames or stale reference versions abort the change.

### Evaluating learned skills and memory labels

Use `evaluate_skill_cases` with a trusted temporary directory, a vector of episode JSON strings and an input object. Each episode has a numeric string `id`, `skill`, `trace`, boolean `learn` and a `follow` probe. Positive episodes also have a `boundary` probe. Supply `task`, three distinct `choices` and the correct letter in `answer` for each probe. The optional `split` is `all`, `general` for ids 1–16, or `project` for later ids.

| Mode | Result |
| --- | --- |
| `check` (default) | Verify note storage, reloads and scoring with marker notes. Return episode, probe and expected write counts. |
| `learn` | Return the skill guidance and an `episodes` array with opaque ids, instructions and traces. Ask the participant for a JSON object mapping each id to a note or an empty string. |
| `probe` | Return a `probes` array with loaded instructions, tasks and choices. Omit `notes` for the baseline. Supply the notes object for the candidate. Use independent participants or contexts. |
| `score` | Pass `notes`, `baseline` and `candidate` objects keyed by the corresponding opaque ids. Probe values must be A, B or C. The report separates writes, misses, transfer gains, regressions and boundary errors. |

Each render creates and removes its own private learned-skill store, with local tools only. The earlier session adds notes and a later one loads the procedures. Commands from the cases are never run. The native suite uses the 24 sanitized episodes and 38 probes from the pin. A storage or scoring check makes no claim about a model’s performance.

For `evaluate_classifier`, use the same input as `classify_candidates`. Each item also needs a `kind` array of acceptable labels and may specify the expected `about` subject. The classifier receives the statement, scope and provenance. The report includes `passed`, `total`, `correct`, `errors`, `uncued`, `general` and `usage`. Misclassifications appear in the report. Invalid inputs, cancellation and generation failures use the error envelope. Tests use deterministic fixture replies for the 20 pinned statements.

The skill export tests share three inventory procedures across two sessions in one temporary workspace. They switch the saved ledger format between sessions, check a one-off override, and run the release checks in a temporary directory with a private home. The assertions use the recorded exit status even when output looks like a successful exit.

### Replaying retrieval evaluations

Both `fixed` and `script_sql` accept recorded answers. No download, agent or judge runs inside this package. Keep the trusted labels separate from what the participant receives.

1. Call `retrieval_prompts(arm, questions)` with the labeled questions as a vector of JSON strings. Apply each returned `callerAcls` to the archive before exposing tools. Send only the prompt to the participant. The fixed arm uses search and history. The script arm uses the read-only `mem` namespace.
2. Record one JSON object per `id`, with an `answer` or an `error`. Include `inputTokens`, `outputTokens`, `latencyMs` and the tool `events` array to measure cost. When events are unavailable, provide `toolCalls`, `memoryCalls`, `historyCalls`, `sqlCalls` and `sqlErrors`. Omitted counts default to zero.
3. Call `evaluate_retrieval_answers(arm, questions, traces)`. It matches ids, checks forbidden patterns before required facts, and reports access leaks, failures, usage and per-category totals. The 14 pinned questions and example traces in `retrieval_trial_tests.blood` exercise the scorer. The examples are synthetic and say nothing about model accuracy.

For BEAM, supply local chat and probe JSON. Start with `beam_targets("100K:1-4,10M:all")` or a smaller selection. For each `BeamTarget`, call `prepare_beam_history(mut batch, target, chat)` with a fresh `ArchiveBatch`. It replaces the batch on success. Write the batch to an isolated private archive for this chat. Never reuse another chat's history for a probe.

Use a `BeamRun` with the target, arm, model id and optional per-category cap. Call `beam_prompts(run, probes, checkpoint)`, passing `{}` for the first run. A checkpoint includes `modelId` and previous `results`. Only successful answers with the same arm, target, question and position can be reused. Call `beam_judge_prompts(run, probes, id, answer)` after collecting the answer. Pass the `id`, `answer` and one raw judge string per criterion in `replies` to `grade_beam_answer(run, probes, trace)`. Record an agent or judge failure in `error` or `judgeError`. Use `agentLatencyMs` and `judgeLatencyMs` for separate timings. Call `summarize_beam(arm, rows)` with the graded results. Failures count in the denominator.

### Storage and boundaries

All persistent paths are below `root/knowledge`. Treat this directory as private application data. JSON files are local plaintext.

| Path under `knowledge/` | Contents |
| --- | --- |
| `memory.json` | Entries, proposals, history, notes, thread mappings, dismissals, review evidence and feedback |
| `memory-reads.json` | Read counts and most recent read times by memory id |
| `moment-words.json` | Aggregated word counts and a bounded list of processed threads |
| `archive.json` | Optional authorized thread histories, thread events, versions and organization events |
| `accounts/<digest>/knowledge/` | Separate archive and memory data for a nonlocal account |
| `watch.json` | Model-assisted watch decisions, budgets, rejections, usage and unresolved evidence |
| `calls.jsonl` | Bounded model call records |
| `dreaming.json` | Last daily pass timestamp and any legacy usage records |
| `discovery-<digest>` | Per-group discovery generation and cancellation state |
| `skills/<project-key>/<name>/` | Learned `SKILL.md` and supporting files |
| `skills/<project-key>/.meta/<key>/` | Version history, uses and separate notes, with independent cases in `evals.jsonl` after the first case write |
| `skill-sources.json` | Configured sources, dismissed detections and staged inspection references |
| `skill-sources/fetch-<uuid>/contents/` | Managed repository checkout |
| `builtins/<name>/SKILL.md` | Default document materialized on explicit open or reveal |

Writes take filesystem locks and use `bw.save` for atomic replacement. Multi-file learned edits validate all paths first and attempt rollback after a write failure. Independent files do not share a crash-atomic database transaction. Corrupt documents and unsafe storage links fail closed. An interrupted clone can leave an unreferenced private checkout. The host owns data-directory permissions, user confirmation, backups, cancellation of live tasks and authentication of every RPC.

The credential guard recognizes common key shapes, private keys, signed token shapes, common HTTP authorization headers, URL credentials and explicit assignments. As in Werk, only the guard of the memory watch looks for personal data: an email address, or a payment card number that passes the Luhn check, in the text, the details or the file body of a fact. The local review of a thread applies the same guard to the facts that it would save. Every other step screens credentials and the saved keys. Thread, project and request identifiers go through the credential screen. The package does not inspect private key stores or consult a live registry of saved credentials. Pattern checks cannot identify every secret or all personal information. Explicit user entries, project rules, skill instructions, artifacts and answers can contain sensitive or untrusted content. Keep them in the intended thread, escape them when constructing model prompts, and keep them out of logs. Content returned by `load_skill` may be included in a session export.

### Upstream mapping and limits

| Werk area | Blood implementation |
| --- | --- |
| `protocol/src/long-term-memory.ts`, `host/src/stores/memory-store.ts`, `host/src/handlers/memory-handlers.ts` | `protocol.blood`, `store.blood`, `rpc.blood`, `groups.blood`, `search.blood`, `memory_reads.blood` |
| `host/src/data/memory-backend.ts` and `memory-storage.ts` | `memory_backend.blood`, `memory_storage.blood`, `memory_thread_log.blood` and `backend_archive.blood` cover ordered records, documents, logs, leases and read projections in memory |
| `host/src/data/pg` memory and event stores, `host/src/memory/memory-sql-tool.ts` | `memory_migrate.blood`, `archive_*.blood`, `postgres_*.blood`, `memory_sql*.blood` |
| `core/src/intelligence/memory`, `host/src/memory-watch`, `core/src/control/capabilities/app/memory-tool.ts` | `observe.blood`, `transcript.blood`, `review.blood`, `watch.blood`, `memory_tool.blood`, `render.blood`, `recall.blood`, `recall_hook.blood`, `moments.blood` |
| `core/src/control/loop/memory-scheduler.ts`, `core/src/intelligence/memory/observer.ts` and `prompts.ts` | `session_*.blood`, `memory_session.blood`, `observation_worker.blood`, `observer*.blood` and `reflection.blood` |
| `host/scripts/memory-replay.ts`, `host/scripts/memory-reflect-replay.ts` | `recall_replay.blood` and `observer_replay.blood` |
| `core/scripts/memory-classify-eval.ts`, `host/evals/skills/run.ts` and `cases.ts` | `classifier_eval.blood`, `skill_evaluation.blood` and the pinned fixtures in the corresponding test files |
| `host/evals/skills/desktop.mjs` and `pack.mjs` | `skill_export_tests.blood` exercises cross-session exports and release checks through native skill and ledger APIs |
| `host/evals/memory/run-sql-ab.ts` and `run-beam.ts` | `retrieval_trial.blood` and `beam_*.blood` prepare local histories, prompts, checkpoints and scoring from recorded replies |
| `host/evals/memory/fixtures/core-experience.ts`, `cases/core-experience*.ts`, `run-retrieval.ts` | Synthetic conversations, deterministic generators and scoring in `retrieval_*_tests.blood` |
| `core/src/intelligence/memory/discover.ts` and `host/src/issues/project-memory-discovery.ts` | `discovery.blood`, `project_review.blood` and `projects.blood` |
| `protocol/src/skills.ts`, `core/src/skills`, `host/src/skills/skill-sources.ts` and `docs/cli-ci-contract.md` | `skills*.blood`, `frontmatter.blood`, `source*.blood` and `bundled.blood` |
| `host/src/memory/skill-watch.ts`, `core/src/intelligence/skills/pass.ts` and agent tool implementations | `learned*.blood`, `skill_watch.blood`, `skill_events.blood`, `skill_pass.blood` and `tools.blood` |

This is a local Blood port of the above interfaces. It uses a new on-disk layout and does not directly open Werk databases or histories. The host provides checkout and group metadata. The default memory tool searches retained notes and turn excerpts. The archive API additionally reads authorized history supplied by its host. Named-group context requires a thread-aware tool or recall request. The generic `context` function has no thread identity. The separate context package handles request compaction and repeated-read reduction.

Review, discovery and filing use local rules plus optional host-provided inference. Hosts drive the session scheduler and supply the observation worker. The package has no built-in provider connections, vector retrieval, MCP transport or cloud memory sync. A static script scan cannot resolve arbitrary dynamically constructed commands. The frontmatter reader supports the upstream top-level string subset, including indented and block values. It is not a full YAML implementation. Memory matching uses the upstream ASCII search-term strategy and a local field-weighted ranker. Unicode normalization does not implement full NFKC. The bundled skill documents and model instructions derive from the pinned n8n Werk `packages/host/skills` and `packages/core/src/intelligence` under Apache-2.0. See the repository license and notice.

## Verification

The [knowledge parity table](../../parity/pairs/knowledge.tsv) pairs individual upstream declarations with native tests. The partial rows identify remaining differences in database execution, desktop session creation, workspace deletion and the script runtime. The generated one-shot outcome cases run together in the native session suite and have no static mapping.

The three optional PostgreSQL tests require the [marked disposable Linux fixture](POSTGRES.md). With no fixture configured, they report a skip. See the same guide for bound memory searches, proposal review, edits and history restoration. The archive tests that exercise local persistence, queries and access controls run independently.

The native Core Experience baseline uses the pinned 24 labeled queries, 15 memories and 358 synthetic conversations. It checks expected memories, top-five thread recall, decision order, visibility, and the original messages at turns 187 and 164. The test generates the noisy tool output locally and never executes a command from the corpus. It exercises the local index with visibility filtering enabled.

The hard split uses 630 threads and 4,680 messages. The extreme split uses 4,617 threads and 29,640 messages, including the 350-turn webhook trace, four revisions of the production limit and 80 repeated updates. Each test evaluates every label and enforces all 22 lexical cases. The pinned concept-only cases count toward the score. The local index currently misses four of those queries in the hard split and six in the extreme split. The measured results are 24/24 for the baseline, 22/26 for hard and 22/28 for extreme.

Set `BLOODYWERK_RETRIEVAL_REPORT=1` and add `-k "Core Experience" --show-output` to the native test command to see all three scores, mean recall and reciprocal rank in the first five results, and each missed check. These are local retrieval measurements. PostgreSQL rank and provider behavior require separate runs.

Run from the repository root with the pinned compiler after bootstrap. On a shared machine, prefix each compiler command with the build queue launcher.

```sh
export BLOOD_NO_VERDICT_CACHE=1
.local/toolchain/blood --frozen check packages/knowledge
.local/toolchain/blood --frozen lint packages/knowledge
.local/toolchain/blood --frozen test packages/knowledge --engine native --timeout 180
.local/toolchain/blood --frozen test packages/knowledge --guard --timeout 180 --slowest 8
```

Tests use Blood temporary directories and fixed environment maps for filesystem discovery. The suite covers memory revisions, proposal expiration and stale decisions, approval policies, large named groups, guarded review, event replay, standing rules, discovery cancellation, question delivery, staged bundles, marketplace plugin selection, learned skill use and restoration, maintenance checks, and safe handling of failed source refreshes. Source checks create isolated local Git indexes. Repository tests validate clone command construction, cached snapshots and preflight errors without contacting the network, reading personal credentials or launching the desktop opener. A real clone, SSH authentication and OS document opening therefore remain integration checks.

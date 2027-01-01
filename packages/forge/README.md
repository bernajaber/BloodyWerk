# Forge

Blood 0.0.25 port of Werk's GitHub checks, repository picker, branch PRs, reviews, issue links, Linear planning, project activity and launches. The RPC entry points are `forge.methods()` and `forge.call(name, args, root, cwd)`.

The caller supplies `std.sys.Fs`, `std.sys.Env`, `std.sys.Clock`, `std.sys.Process`, `std.sys.Random` and `std.sys.Net`. The settings RPC needs the network service. Pass the private absolute app data directory as `root` and the resolved absolute checkout as `cwd`. The host must resolve a thread or Place before dispatching a checkout operation. Project reads resolve the project's main folder through workspace for connector permissions. The input is a JSON array encoded as a string. Results are JSON strings with `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}`. Case-sensitive names come from the upstream IPC channels.

## RPCs

In the tables, `place` means `{projectId,worktreeId,placement?}` with a nullable worktree ID. A `checkout` is a Place or a thread ID. Placement defaults to `local`. A trailing `?` indicates an optional field or argument.

| GitHub method | Argument tuple | Value |
| --- | --- | --- |
| `getChecks` | `[place]` | ChecksView with PR, CI, review threads, top-level comments and viewer, or a reason for unavailability |
| `getCheckLog` | `[place,jobUrl]` | Last 200 log lines, or null |
| `createPullRequest` | `[place,{title,body,base?}]` | Refreshed ChecksView |
| `suggestPullRequest` | `[place,{base?,threadId?}?]` | Generated title and body from committed changes |
| `replyToPrComment` | `[place,prNumber,commentId,body]` | Refreshed ChecksView |
| `resolvePrThread` | `[place,graphqlThreadId]` | Refreshed ChecksView |
| `postPrComment` | `[place,prUrl,body]` | Refreshed ChecksView |
| `editPrComment` | `[place,commentId,body]` | Refreshed ChecksView |
| `deletePrComment` | `[place,commentId]` | Refreshed ChecksView |
| `listGitHubRepos` | `[]` | Recent repositories, connection status and default clone/workspace paths |
| `cloneGitHubRepo` | `[{url,githubRepo?,parentDir?}]` | Verified local checkout path |
| `getBranchPr` | `[checkout]` | Branch PR or null |
| `postPrReview` | `[checkout,{prNumber,headSha,event,body,comments}]` | Review URL in `{url}` |
| `getWorktreePrs` | `[projectId,placement?,worktreeIds?]` | Map keyed by worktree ID. A null entry means no PR. Failed lookups are omitted. |
| `listPullRequests` | `[projectId,placement?]` | Open PRs ranked by requested review, authorship and update time |

Review events are `COMMENT`, `APPROVE` and `REQUEST_CHANGES`. Each inline comment has `path`, `line`, `side` (`LEFT` or `RIGHT`), `body` and optional `startLine`. Forge verifies the live open PR head and checks comments against the paginated files and patch hunks. It verifies the head again after reading the diff. The POST pins `commit_id`. GitHub performs final line validation when it omits a large patch with positive change counts.

| Issue and project method | Argument tuple | Value |
| --- | --- | --- |
| `getProjectIssues` | `[projectId,placement?,include?]` | Issues by requested ID, team statuses, connected flag, optional linkedTasks and threadLinks |
| `setThreadIssue` | `[threadId,issueIdOrUrlOrNull]` | null |
| `linkThreadTask` | `[threadId,{ref,source?,key?}]` | null |
| `unlinkThreadTask` | `[threadId,source,id]` | null |
| `listRecentIssues` | `[query?]` | Assigned or matching issues |
| `groupLinearIssues` | `[projectId,{query?,issueIds?,linearProjectIds?}]` | Search results or resolved issues and projects with membership |
| `projectTicketPlan` | `[projectId,groupId,mode?]` | Plan, links, fetchedAt, refreshing and optional warning. Mode can be `cached` or `refresh`. |
| `validateProjectTicket` | `[projectId,groupId,issueId]` | Fresh, verified ready Linear issue |
| `projectCatchUp` | `[projectId,groupId,resumeThreadId?]` | Waiting questions, approvals and outcomes |
| `startProjectTask` | `[projectId,groupId,taskIdOrIssue,branchOrNull,reviewedTitle]` | ID of a blank, linked thread. A Linear ticket uses `{issueId}` with a null branch for a plain folder, or the exact reviewed plan branch for an empty worktree chat. |
| `replyProjectQuestions` (session only) | `[projectId,groupId,[{threadId,requestId},...],text]` | One result per request, with an error when the card can no longer be answered |
| `launchProjectTickets` | `[projectId,groupId,[{issueId,branch,revision},...]]` | Per-ticket `{issueId,threadId,queued:true}` or `{issueId,error}` |

`include` accepts Linear IDs or issue URLs and explicit `thread:<id>` references for archived threads. Explicit unlinks persist. Automatic Linear matches are verified in branch, cached PR, first-message order, with at most five candidates per source. The first message is scanned for threads active within 14 days. Plain can use a trusted MCP server to resolve a thread reference. Existing tasks are read from `todosSnapshot`.

## Configuration and safety

| Trusted host variable | Behavior |
| --- | --- |
| `BLOODYWERK_GH` | Optional absolute path to trusted gh. Defaults to common Homebrew and system locations, and on Windows to the folders of `PATH` and the standard install folders. |
| `BLOODYWERK_GITHUB_CLONE=1` | Enables cloning credential-free GitHub.com HTTPS or SSH URLs. Clones default to `root/repos`. |
| `BLOODYWERK_CLONE_PARENT` | Explicitly allows one additional absolute clone parent. |
| `BLOODYWERK_LINEAR_KEY` | Optional personal Linear API key for read-only GraphQL over system TLS. This takes priority over MCP. |
| `BLOODYWERK_LINEAR_MCP` | Trusted Linear server name. Defaults to `linear`. The host verifies the requested read grant, connection and tool definition without replacing an active model’s discovery receipt. |
| `BLOODYWERK_LINEAR_ACCOUNT` | Stable, account-specific MCP identity, changed on account switches. Without it, MCP display caches are disabled. Direct API caches use a digest of the key. |
| `BLOODYWERK_FORGE_SUMMARY_MODEL` | Optional exact saved model ID for new local project outcomes. The host also requires the profile's approved background route for that connection and enabled prompt suggestions. The default is local counts. |
| `BLOODYWERK_PLAIN_MCP` | Enable Plain lookups on this trusted server. The reader prefers `get_thread`, `getThread` or `thread` and falls back to `search_threads` or `searchThreads`. |
| `BLOODYWERK_FORGE_LAUNCH=1` | Allows local project worktree, thread and queue creation. |

Use an already authenticated GitHub CLI. Only gh receives `GH_TOKEN` or `GITHUB_TOKEN` in the child environment. Commands use structured arguments, bounded capture and timeouts. Checks use the same gh arguments as Werk, so the text of a comment or a pull request is a command line argument that other processes of this computer can read while gh runs. The Linear curl configuration travels on stdin. Clone URLs with embedded credentials are rejected. Command stderr is classified into fixed messages. Forge checks for configured GitHub and Linear credentials in command arguments, RPC inputs and returned text. The log viewer and PR draft input mask common credential markers and PEM blocks. Masking cannot identify every secret, so treat CI logs and committed changes as sensitive.

The production command adapter targets Unix systems with `/usr/bin/git` and `/usr/bin/curl`. On Windows it finds Git with `gitops.windows_git` and the GitHub CLI with `gitops.windows_gh`, and it uses the curl that Windows includes. Neither Git nor gh is taken from the project or another checkout. PR creation runs `gh pr create` and adds a line that links this repository, "Made with BloodyWerk", unless the body already has that line or a Werk or Loop footer. It does not push commits. Each comment action sends one gh call, and Forge does not read the comment first. GitHub decides if the account may edit or delete it, and the desktop offers these actions only for the comments of the viewer. GitHub writes need the gh sign-in of the user, as in Werk. The desktop also asks for a confirmation before each one, including those that Werk sends after one click. No setting turns them on or limits them to one repository. The desktop sends them through `werk rpc`, which does not ask again. That gives a local program nothing more than `gh` itself does. The server refuses these methods unless its operator lists them in `EXTRA_METHODS`, and then it does not ask either.

Forge asks the `gh stack` extension for the stack when it is installed. Pull request addresses in a stack are the ones that gh returns.

Checks cache successful repository discovery for one minute per checkout and origin. Writes verify the repository again. On a review head mismatch, Forge compares the two commits locally. If the live object is missing it attempts to fetch just the approved repository’s PR head over HTTPS, without moving a branch or replacing `FETCH_HEAD`. A failed comparison still refuses the review.

Forge checks the selected server's read grant and live tool definition through `connectors.invoke_assigned_read`. Grant only the needed tools from `get_user`, `get_issue`, `get_project`, `list_issue_statuses`, `list_issues`, `list_projects` and an optional Plain thread reader. A Plain search requests five results and accepts only the requested ID or short key. The recent picker uses the active folder. A connector error preserves existing automatic links unless the response explicitly identifies a missing record. The standalone `forge.call` makes no Linear writes.

### Session dispatcher

The Blood host routes Forge methods through `session_call` and publishes committed turn boundaries through `session_event`. Each invocation consumes its own outcome jobs and performs plan reads synchronously. The host keeps automatic Linear transitions disabled and delivers reviewed ticket starts through the workspace queue. Opening a drawer can backfill local counts but cannot submit a conversation to a model.

The host answers a single text or choice question only from a resumable interactive turn. It checks the saved approval against the last committed request, model connection, project, group and checkout while holding the turn lease. Other approvals still require the original conversation. The read-only `project_brief` tool is offered to eligible interactive project turns on saved connections. It uses local evidence and the same private workspace exclusions as application tools. A model connection alone does not authorize a Linear read.

The optional summary helper must match both the explicit model ID and the current profile route stored under `bw.PROMPT_VIEW`. Billing requires the same approval at the start and finish, a saved primary connection, enabled project memory and a matching idle session sequence. Subscription helpers are excluded. The host publishes the finished event first, then consumes the summary job before returning from the turn.

An owning host can expose `forge.session_methods()` through `forge.session_call(host, name, args)`. Construct `forge.SessionHost` from the private state directory and resolved checkout. Bind its services once for that host. Keep the queue alive across requests and drain it from a worker outside the event loop.

- `IssueHost` supplies live Linear connection state and task records outside the active Todo snapshot. It receives workspace broadcasts after link commits, overlay removals on explicit edits and `projectLinearChanged` for refreshed plans. An empty removal ID clears all matching source links except `keep`. `SavedIssueTasks(root, cwd)` reads individual saved tasks and applies overlay removals under the task store lock. `StatelessIssues` uses snapshots and connector reads alone.
- Supply `LiveQuestions` from the real sessions and `TicketTurns` from the turn runner, or use `QueueOnly` for durable ticket delivery. The session dispatcher rechecks group membership and question IDs before sending each batch. When using the session dispatcher, route `replyProjectQuestions` to it once. The deferred reply handler in `knowledge` serves hosts without live sessions.
- `ProjectQueue` implements `ProjectBackfill`, `PlanRequests` and `ProjectJobs`. An expired plan returns saved data with `refreshing` set. A manual refresh waits for fresh data. The queue coalesces repeated requests and rechecks the current project, group and Linear account before a deferred read. It holds at most 4096 waiting jobs. At capacity a plan read refreshes inline and optional backfill can be requested again on a later read.
- After appending a live event, call `forge.session_event(host, threadId, event)` with its assigned sequence number. Starts preserve the previous outcome. Withdrawals restore it and notify the drawer. Eligible finishes schedule summary work. Once the registry has published idle, call `forge.run_project_job(host)` with the same queue, `IssueHost`, `ProjectPrivacy` and `ThreadSummaries` until it returns false. A true return means the worker consumed one job, including any that became obsolete.
- Leave `started_at` at zero and use `ManualLinear` to disable automatic status changes. To opt in, supply the host startup time in milliseconds, an authorized `LinearWorkflow` and `QueuedLinearRefresh`. A live first turn or a successful PR poll can then advance an explicitly linked issue. Use the resolved thread checkout for `getBranchPr` and the main project directory for `getWorktreePrs`. Bind the workflow to the same project and account. A successful transition queues a refresh of every linked group. Custom `LinearRefresh` implementations must schedule their work without polling PRs inside the callback.

### Host workflow events

The host's shared approval helper checks the verified connector identity for ordinary and nested tool calls. A write to the configured `github` server or an aliased GitHub client requires a matching interactive review. The connector's normal write grant and policy still apply. A saved rule that names only the tool and server cannot approve a different account. The host validates bot ownership and the bot's own grant before honoring its automatic write policy. Ephemeral turns cannot approve a GitHub write.

For a follow reply, the review keeps the resolved input, item key and preview. The host adds a connection binding for the original arguments, including any opaque item handle. The connector rechecks the item and connection immediately before dispatch. The binding never becomes a tool argument.

For a GitHub MCP action, call `forge.github_write_gate` with the evaluated policy decision and `McpOrigin` before applying saved approval rules. Bind `SessionGithub` to the host's trusted GitHub server names and bot ownership, or supply `GithubConnections` from the live session. The gate checks the active client even when the server is named differently. Otherwise permitted writes require a prompt under both `auto` and `yolo`. Read-only actions, existing denials and actions owned by the bot policy are unchanged.

The owning host can opt into `forge.advance_linear_issue(id, step)` using the separate `LinearWorkflow` service. `VerifiedLinear(LinearAccess { root, cwd, policy, catalog })` accepts a persistent preflight's verified descriptor array and matching host policy. The connector requires an already authorized `yolo` policy, read grants for `get_issue` and `list_issue_statuses`, and an explicit write grant for `save_issue`. Each invocation revalidates the receipt. Direct API keys disable this adapter. The host remains responsible for checking caller ownership and write permissions. Do not elevate a turn's policy to enable this workflow.

`forge.observe_linear_event(root, cwd, boot, event)` takes the host startup time in milliseconds and a `LinearEvent` after a live first turn, thread PR or worktree PR. Provide `LinearRefresh.refresh(project)` to update the project view after a successful change. A transition requires an explicit issue link, a unique team workflow, verified closed blockers and an unchanged final read. Per-thread locks and durable markers serialize updates and prevent replay after restart or rejection. The host must wire those events explicitly. The standard RPC dispatcher does not initiate transitions.

### Project activity

The ordinary `projectCatchUp` RPC returns waiting cards and saved outcomes. It uses counts from the latest eligible turn when an outcome is missing. Backfill includes at most three recent unread threads, counting cache hits, plus the requested resume thread. No model or live approval session is needed.

An owning host can supply the following capabilities separately.

- `forge.project_catch_up` accepts the same arguments and calls `ProjectBackfill.request` to schedule missing outcomes. The host can call `forge.request_thread_outcome` after publishing idle and forward start and withdrawal events to `forge.observe_outcome_turn`. Provide `ThreadSummaries` to check model eligibility, generate a summary and push `projectCatchUpChanged`. The host must restrict the model to the configured small model or the thread's own model. Summary prompts omit logs, code fences and links. Forge falls back to counts when suggestions are off, a model is unavailable or its response fails validation. It keeps accepted results and pending replacements in `root/forge/activity`.
- `forge.reply_project_questions` accepts the `replyProjectQuestions` arguments with a `LiveQuestions` service. Only the current session can answer one pending text or choice question. The host must recheck the request ID on delivery. Stored events alone cannot authorize a reply.
- `forge.project_evidence` reads local Git metadata, visible thread history and workspace memories through `EvidenceSources`. It does not send the result to a model. For both evidence and summaries, bind `ProjectSecrets(values)` to current settings and connector secrets, or provide the host's own `ProjectPrivacy.sensitive`.
- `forge.project_brief` combines those local facts with a verified Linear plan. Supply the host's thread and project IDs and permitted MCP servers in `BriefContext`. The only model argument is an optional `ticket` string for more detail. A thread without Linear access receives no provider or cached ticket data. The brief rechecks membership after reading evidence, limits thread and file lists, and flags overlapping paths. Treat all returned text as untrusted reference material. Starting work still requires a reviewed selection.

For the local Blood stores, `forge.workspace_brief(origin, args)` derives the group from the requesting thread and binds `WorkspaceEvidence` automatically. The reader queries up to 12 private or organization memories in that project when memory is enabled. It extracts the final assistant text from the most recent committed turn in each visible session tail. Missing, incomplete, oversized and withdrawn replies contribute no excerpt. The brief checks the thread, group, checkout membership and Linear account before reading a plan and again before returning it.

For a local summary worker, bind `WorkspaceSummaries(SummaryAccess { root, cwd, models })` to the same host and state directory. The list of approved saved model IDs defaults to empty. When prompt suggestions are enabled, the configured small model must be on this list. With no small model configured, an approved saved thread model may be used. The worker recomputes the prompt from persisted events, checks the selection again, and sends only the bounded evidence and a tool-free instruction. One logical model call has a 350-token output budget and a 20-second transport deadline. The shared model transport may retry transient responses within that deadline. Usage is recorded locally without prompts. Unavailable models, rejected responses and accounting failures produce the count fallback.

### Project starts

The ordinary `launchProjectTickets` RPC persists an untyped message for the workspace queue. An owning host with a live runner can call `forge.launch_project_tickets` with the same arguments and a `TicketTurns` service. For each independently verified selection, `start` receives the new thread ID and a message containing only text and empty attachments.

Return `Started` after delivery or `Queue` while a Git job holds the thread. Use `Declined` only for a definite rejection. Forge then asks the host to discard the unstarted thread. The host must check that it still owns a fresh, unused thread. An unconfirmed delivery, failed cleanup or ambiguous queue receipt preserves the thread for inspection. Created checkouts are always retained on failure.

For Todo views, `forge.project_task_snapshot(root, cwd)` joins the current task snapshot to visible threads created by project starts. It preserves task-owned links and omits ambiguous or deleted associations. The overlay survives restart and does not change the Todo store.

## Host integration and limits

- Direct Blood dependencies are `bw`, `workspace`, `gitops`, `tasks`, `settings`, `models`, `ledger`, `knowledge` and `connectors`. Forge adds no native FFI.
- The local ledger counts successful picker, link, unlink and PR creation actions only with prior consent. Background polling emits nothing. The ledger persists aggregate counts without issue IDs, repository names or other event properties.
- The host supplies local checkout routing. Direct cloud checks return the upstream unavailable reason. Cloud PR reads are empty and cloud mutations are rejected. No cloud execution, GitHub Enterprise or cross-fork PR creation is implemented. Checks read the first 50 review threads, 50 comments per thread and 50 top-level comments. A branch PR cache lasts one minute and may supply a stale sidebar result on transient lookup errors for up to a day.
- `suggestPullRequest` sends up to 60,000 UTF-16 units of committed changes and up to 30 commit subjects of 512 units each to the configured small, thread or default model on request. It never creates a PR. Missing model access or a failed comparison returns an error.
- Workspace owns threads and tasks owns Todo items. Their current public APIs lack generic setters for thread issue metadata and existing Todo-to-workspace-thread attachments. Forge persists associations atomically under `root/forge/links`. Merge `getProjectIssues.threadLinks[threadId]` into the corresponding thread's `issue` and `links` display fields. The host implements task-owned mutations and broadcasts through `IssueHost`. Forge excludes stale links when their threads disappear but does not garbage collect these files.
- The `projects` feature flag gates group lookup, planning, validation, catch-up and launches. Todo starts also require `todos`. The planner checks up to eight linked projects, 50 tickets and 25 external blockers, retaining additional rows for display. The stateless dispatcher refreshes synchronously. Cached display data may survive outages with a warning. If a project listing stops partway through, verified pages are kept. Older members missing from those pages can still appear in the links display. Validation and launch always reread live membership, relations and status. Pass the exact opaque revision and branch returned by Forge. Revisions are computed from canonicalized JSON.
- The host chooses which dispatcher to expose. Only the owning host can supply live sessions, forward committed events, run the queue and authorize the summary model.
- A batch accepts one to five distinct reviewed tickets and branches. A nonblocking state-directory lock covers verification and launch, including direct project starts. Overlapping attempts return a busy error. Queue acceptance confirms persistence only. The host's regular turn runner must consume the message, for example through `runQueuedMessage`. Forge never force-deletes a checkout or silently substitutes a branch.

## Verification

From the repository root, run the pinned compiler after bootstrapping.

```sh
.local/toolchain/blood --frozen check packages/forge
.local/toolchain/blood --frozen lint packages/forge
BLOOD_NO_VERDICT_CACHE=1 .local/toolchain/blood --frozen test packages/forge packages/host/forge_*tests.blood
```

Tests use recorded subprocess and service interactions, memory filesystems and isolated temporary directories. The storage fixtures simulate process and network operations while exercising the workspace, settings, knowledge and task stores. They cover a blank Todo thread, a Linear ticket with a scripted GraphQL response, and a brief built from persisted project notes and assistant deltas. The queue test checks that a mismatched turn cannot consume the message and that a matching turn does. No live GitHub, Linear, Plain, model or user repository access is required.

Some parity fixtures run local Git with a disposable bare repository, a restricted environment and only the file transport enabled. They replace GitHub responses with a Blood service. The checks tab protocol tests live in `packages/host/forge_protocol_tests.blood`. The workflow and launch tests exercise connector preflight and local HTTP fakes. The summary test in `packages/host/forge_summary_tests.blood` checks the actual outbound body, the usage record and the stored result against a keyless loopback model, including fallback after rejected responses.

The fixtures follow Werk's `checks-gh`, `checks-handlers`, `github-repos`, `branch-pr`, PR review, `issue-link`, `issue-service`, `ticket-plan`, `linear-cache`, `project-catch-up`, `project-launch` and project task starter behavior.

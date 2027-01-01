# Git operations

This Blood package implements Werk's local Git RPCs with the installed Git CLI. It uses the standard library and the workspace `bw` package. No shell, GitHub client or background process is required. Start with a trusted local checkout and a private app data directory outside that checkout.

## Calling the package

```blood
pub fn methods() -> Vec<str>
pub fn call(name: str, args: str, root: str, cwd: str) -> str
    needs { std.sys.Fs, std.sys.Env, std.sys.Process, std.sys.Random, std.sys.Clock }
```

Pass a case-sensitive method name and a **JSON array** of positional arguments. The return string contains either `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}`. Void methods return JSON null. For a successful `WorktreeResult`, inspect `blocked`, `queued`, `warnings` and `conflicts` before assuming the operation completed. A blocked operation needs the indicated consent before calling it again. Unknown methods report `Unknown method`.

`root` is the absolute app data directory. `cwd` is an absolute, caller-authorized project directory. The caller owns project membership and the mapping between thread IDs and folders.

- **Project operations** take the project's main folder as `cwd`. This includes worktree management, branch listing, switching, the Git queue, sync and merge.
- **Thread operations** take the actual thread folder as `cwd`. Resolve the thread ID through the workspace's `resolveCwd([threadId])` first, including for a linked worktree. Pass the same ID in the Git argument array. Git uses that ID for edit ownership.
- **Place operations** accept `{"projectId":"p","worktreeId":null}` for Local or a registered worktree ID in place of null. Optional `placement` must be `"local"`. Supply the main folder for Local. For a linked Place, supply the main folder or that worktree's already-resolved project folder. Both paths resolve through the project registry and Git's checkout list. Removed IDs fail with `Worktree not found.` and never fall back to Local.
- **Checkout** means either a thread ID or a Place. With one invocation per repository, a multi-root host must select the correct folder before calling. A project at `/src/app/client` in the repository `/src/app` maps to `<linked-root>/client`. File changes are relative to that project folder. Branch switches, sync, merge and conflicts operate at repository scope.
- Give file methods literal project-relative paths, absolute paths inside the project or paths prefixed by the project folder's basename. For ambiguity, use absolute paths. Submit files individually. Traversal, Git metadata, directory selections, nested repositories and symlinks in parent components are rejected. A symlink leaf represents the link itself. Conflict paths are relative to the checkout root and must be returned by `getConflicts`.

For example, start with the main folder as `cwd`, call `createWorktree` with `["p",{"branch":"topic/one","from":"main"}]` and take the returned `value.worktreeId`. With the same `cwd`, pass `[{"projectId":"p","worktreeId":"<id>"}]` to `resolveGitCheckout`. Use the returned path as the working directory for a thread on that branch. Use `[{"projectId":"p","worktreeId":"<id>"},["src/main.blood"]]` with `stagePaths` to stage just that worktree's file.

## Method reference

These are the argument arrays for the 43 local Git channels. A trailing `?` denotes an optional argument. Use `null` for an omitted positional argument before another optional one. `project`, `thread` and `tree` are IDs. `paths` is an array of up to 10,000 strings and must be nonempty for file mutations. `placement` is local.

| Checkout and file methods | Arguments | Value |
| --- | --- | --- |
| `getFileDiff` | `[checkout, path, stage?, base?]` | FileDiff |
| `getFileDiffs` | `[checkout, paths, scope?]` | Ordered FileDiff or error per input |
| `getGitState` | `[thread, paths]` | GitState |
| `getBranchLog` | `[checkout, base?, prTarget?]` | BranchLog or null |
| `getSharedChanges` | `[thread, paths]` | SharedFile array |
| `getStagedChanges`, `getUnstagedChanges` | `[checkout, paths]` | All changed files on that side, using the supplied aliases where possible |
| `stagePaths`, `unstagePaths` | `[checkout, paths]` | null |
| `stageForAgent` | `[thread, paths, shared, others?]` | `{staged,otherStaged}` |
| `commitChanges` | `[thread, paths, message, shared?]` | GitState |
| `commitStaged` | `[checkout, message]` | null |
| `suggestCommitMessage` | `[thread]` | Refused here. The host writes the message with a model |
| `discardChanges` | `[checkout, paths, "unstaged"?]` | Skipped paths |
| `pushChanges`, `pullChanges` | `[checkout, paths]` | GitState |
| `watchCheckout`, `unwatchCheckout` | `[checkout]`, `[]` | null |

A thread's default diff compares HEAD with disk and can exclude other threads' edits. Outside Git the baseline is empty. A Place requires a stage or scope. Single-file stages are `staged`, `unstaged` and `branch`. A branch diff needs a base. Batch scope is `{"stage":"branch","base":"main","head":"<full commit SHA>"}`, with optional `head` to pin a review. Branch logs show the latest 50 commits. Base selection considers an explicit ref, a supplied remote target, the branch's creation reflog and the default branch. Branch files reflect committed changes while aggregate lines include local changes.

The host ignores paths outside the project when grouping `stagePaths` and `unstagePaths` requests. Direct provider calls require every path to belong to the checkout. Both routes validate the complete selection before touching the index.

Selective commits build a private index from HEAD and refresh only the selected paths in the real index. A subfolder's staged commit uses a private copy that excludes other folders. Final changes in that copy carry back to the real index only for files that still match the planned version. Independently staged changes stay intact. What a `pre-commit` hook stages during such a commit is committed and also goes to the real index, including files outside the subfolder.

When `commitAttribution` is enabled, the host adds the selected model and effort to staged thread commits and suggested messages. It records helper labels from the thread's agent events at turn completion. A successful thread commit consumes helper credit. A rejected commit, a suggestion or a Place commit leaves the credit available. Place commits keep the supplied message. Host callers can request the current trailer reminder with `git_commit_note`.

The host keeps the last processed helper event sequence and pending labels in a private per-thread workspace record. With attribution off, helper events advance the sequence without saving new labels. A repeated turn notification after enabling attribution cannot recover those helpers. A plain staged commit can clear damaged credit without first decoding it.

For a local commit preview, pass authorized `CommitFolder` entries to `staged_diff`. The result contains the staged stat and patch plus up to fifteen recent commit subjects. The default limit is 60,000 UTF-16 units. A trailing notice counts omitted units. This helper reads only the requested folders and never sends patches to a model.

The host's `suggestCommitMessage` sends this preview to a model, only when the person asks for a suggestion. It uses the small model from Settings, or the small model of the thread's own connection, with the credential that the model is registered with. If that plan, or the key of a saved model, is not available, it returns an error and does not use another account. If the account of a plan was removed, another connected plan takes its model, as in Werk. The default model, or else the first model, is used only when the chosen model no longer exists. As in Werk, a built-in model exists only while the key of its provider can be read. The call appears in the usage ledger of the thread. With nothing staged or no model, it returns an error and sends nothing.

Thread diffs resolve successful tool edits by file and replay them against the same pinned Git blobs used to display each diff. Batches contain up to 32 paths. Each blob is read by byte length and checked for binary data before decoding. A missing HEAD entry stays distinct from a tracked empty file.

Whole-checkout status uses porcelain v2 to read the branch, revision, upstream distances, changed paths and conflict counts together. On Git 2.37 or newer the status command can refresh the index's untracked directory cache. Project-scoped path queries retain NUL-delimited output and leave optional index writes off.

For a project with several folders the host reads status from each distinct registered local repository. The first Git root supplies the displayed branch and default branch. Each root contributes a row and any conflicts. Detached roots contribute to the total dirty count when all roots are detached. A branch based on its own remote tracking ref is compared to the default branch, including when reading older worktree registrations.

The shared-file choices are `own` (default), `skip` and `all`. As in Werk, `own` splits a file only when edit replay accounts for its full disk contents. An inseparable file is included whole. Choose `skip` to omit it. `stageForAgent` first reports other staged files without changing them. Pass `include` or `unstage` to decide what to do with those paths. Discard skips known shared files and non-Git files.

| Project and worktree methods | Arguments | Value |
| --- | --- | --- |
| `getWorktreeStatus` | `[project, placement?]` | WorktreeStatus |
| `listLocalBranches` | `[project, placement?, repoName?]` | LocalBranch array |
| `listBranches` | `[project, query, placement?]` | BranchChoice array |
| `checkoutLocal` | `[project, branch, placement?, repoName?, create?]` | WorktreeResult |
| `createWorktree` | `[project, input]` | WorktreeResult with worktreeId |
| `listOutsideWorktrees` | `[project]` | Array of `{path,branch}` |
| `importWorktrees`, `deleteOutsideWorktrees` | `[project, absolutePaths]` | WorktreeResult with per-path warnings |
| `renameWorktree` | `[project, tree, name]` | null |
| `reorderWorktrees` | `[project, treeIds]` | null |
| `removeWorktree` | `[project, tree, {threads,force}]` | WorktreeResult |
| `openPlace` | `[place, "reveal"]` | null |
| `swapWithLocal` | `[project, tree]` | WorktreeResult |
| `fetchBranches` | `[project, placement?]` | Boolean |
| `checkDefaultBranch` | `[project, placement?, force?]` | `{fetched,pulled}` |
| `pullCurrent` | `[project, placement?]` | WorktreeResult |
| `syncCurrent`, `syncWorktree` | `[project, sync, placement?]`, `[project, tree, sync]` | WorktreeResult |
| `mergeCurrent`, `mergeWorktree` | `[project, {commit}, placement?]`, `[project, tree, {commit,switchMain}]` | WorktreeResult |
| `gitJob` | `[jobId, action]` | null |
| `getConflicts`, `finishConflicts`, `abortConflicts` | `[place]` | ConflictState |
| `resolveConflict` | `[place, {checkout,path,resolution}]` | ConflictState |

For creation, supply a new `branch` with optional `from`, an `existing` local or remote branch, an absolute `adopt` path, or `{}` for an automatically named branch. Optional `name` and `placement` apply to each form. A new branch normally starts at the fetched origin default, falling back to a local default or current branch. An existing remote branch gets a same-named local tracking branch. Removal accepts `threads` set to `local` or `archive` and a boolean `force`. Force can discard uncommitted work in a managed checkout. Removing an adopted checkout only forgets its registration. Outside deletion requires the exact registered Git path, a clean checkout and no ignored files. Unmerged branches are retained.

`checkoutLocal` can track an origin-only branch. Passing `true` as the fifth argument cuts a new branch and rejects collisions with either local or origin branches. Reordering a subset keeps unlisted worktrees in their existing slots. After moving the main folder on the same filesystem and running Git's worktree repair, registrations follow the Git common directory's filesystem identity. Moving a repository across volumes or replacing it with another clone requires rebinding.

An old app data path may be a symlink to the current data directory. A saved path under that alias resolves to a live managed worktree only when its ID, canonical location and Git repository identity agree. A symlink replacing one checkout or its worktrees folder does not qualify.

The host resolves the account's worktree copy patterns (default `.env*`) and the project's add or replace setting before creation. Only ignored files listed by Git inside the project are eligible. A pattern without a slash matches at any depth. The last matching pattern wins, and `!` excludes a match. Ignored folders that Git reports as directories stay closed. Copies use private permissions, preserve existing files and reject redirected paths. Failures are warnings. Direct RPC callers and adopted worktrees get no copies. Move any ignored files you want to keep before removing a managed tree.

The local host helper `create_for_new_thread` checks for a Git checkout before requesting an optional branch suggestion. It picks a free `werk/` name from the suggestion, message or worktree ID, checking both local and cached origin branches. The caller owns the suggestion and thread assignment.

If a managed worktree folder was deleted outside Werk, removing it also clears its verified Git registration. The operation leaves locked checkouts and unrelated missing records alone. A replacement directory without the original Git link cannot be removed through this operation.

A sync input has `strategy` set to `merge` or `rebase` and a boolean `commit`. A true commit flag authorizes a preliminary work-in-progress commit. The commit stops if it would also include files outside a subfolder project. A true `switchMain` authorizes moving Local to the merge target. A successful worktree merge normally closes the source worktree. A conflict leaves the relevant checkout available for resolution. Use the opaque `checkout` ID and path from the returned conflict state. A resolution is `{"kind":"text","text":"..."}`, `{"kind":"mine"}` or `{"kind":"theirs"}`. During rebase, mine is the user's rebased branch. Either side may represent a deletion. Finish can stop again at another rebase conflict.

During a worktree merge, Git labels saved Local edits with both branch names and a unique identifier. If an integration fails without conflicts, recovery checks the current merge and original branch or detached commit before reapplying those edits. When recovery cannot finish, the error identifies the saved stash and any integration that still needs attention.

`worktree_mounts` takes registered sources and a stored worktree. Each Git folder projects onto the linked checkout at the same relative path. Unrelated folders stay shared. The caller validates these paths before granting access.

Branch listings cache Git's sorted ref output for up to 30 seconds under `gitops/refs`. Changes to HEADs, loose or packed refs, worktree registrations or repository config invalidate a listing. Checkout ownership, query filters and mutations use fresh data. A failed read never enters the cache. Unsupported layouts fall back to Git.

Fetch and pull retry only when Git reports remote-tracking ref contention or a packed-refs lock, after 200 and 600 milliseconds. Overlapping default-branch checks in checkouts of the same repository can share a completed fetch. Each project still makes its own decision about pulling into Local.

## Desktop branch controls

These functions take the caller's current data and return display decisions. The caller owns selection, rendering, prompts and dispatch.

- Pass a branch log to `source_state`, then set the staged, unstaged, committable and request flags. `source_control_action` and `source_control_menu` use tracking counts independently of the selected comparison base.
- Pass the current worktree status and expansion preference to `main_repo_view`. Repositories on different branches always display separate rows. A shared branch or a fully detached checkout lets the user toggle the list. `repos_open_key` gives the preference key for each placement.
- Use `branches_to_record` to identify missing thread branch associations and `rehome_threads` to plan moves after branch switches. An omitted thread stays in place. A returned thread with no worktree target moves to Local.
- `worktree_finished` reports whether a worktree appears deleted, merged or closed. It uses the registered base and status plus any review state the caller already has.
- `TabDiffCache` keeps the most recently viewed `FileDiff` values. Use `tab_diff_key` to separate stages, files and checkouts. A cache holds up to 40 tabs and 16 MiB of UTF-16 text by default.
- `stale_branch` reads worktree status, the auto-pull preference, an optional integration kind (empty when unknown) and the current time in milliseconds. `show_stale_branch`, `active_pull_error` and `pull_action_label` take the resulting view.
- `parse_conflicts` keeps raw text, labels and an optional common ancestor for each merge or diff3 block. `choose_conflict` replaces one block by zero-based index. Its choices refer to file order. Use the returned text in a reviewed text resolution.
- `summarize_git_error` and `fix_git_error_prompt` only format caller-supplied text. A failed Git command returns the output of Git, as in Werk, without the user information and the query of a URL. Other text, such as a header that a tool prints, stays. Review it for other private information before sharing. `parse_git_error_fix_prompt` recovers the supported action and message.

## Host integration and limits

Six additional RPCs connect the synchronous package to its host. The [host integration guide](../../docs/git-worktrees.md) covers lifecycle hooks, queue controls and recovery.

| Helper | Caller responsibilities |
| --- | --- |
| `listGitWorktrees([project])` | Read the ordered Worktree array for workspace snapshots. An empty registry returns immediately without Git. |
| `resolveGitCheckout([place])` | Get the absolute local project path, preserving its subfolder offset. |
| `setGitThreads([[{id,title,events,busy?}, …]])` | Replace the active checkout's thread snapshot, using its resolved folder as `cwd`. Supply successful CoreEvent tool edits and refresh busy flags as turns change. Use `[[]]` to clear it. |
| `listGitJobs([project])` | Read waiting and running Git jobs from the project's main folder. |
| `listGitJobOutcomes([project])` | Read recent host-recorded outcomes in completion order. |
| `pollCheckout([])` | Direct provider callers supply the original `cwd` and emit `checkoutChanged` on a true result. The host resolves the saved checkout ID through the workspace on each poll, so a client may poll from another folder. Each profile has one replaceable watch. |

The host owns thread creation, movement, archival, cancellation and notifications. Refresh thread snapshots in both the main and linked project folders before a merge or swap, and in the affected folder before a sync or removal. Without a thread snapshot, Git sees no shared ownership or busy turns. Queued operations are persisted until the host calls `gitJob` with `run` after affected turns stop, or `remove` to cancel. Jobs sharing a checkout run in request order. A worktree merge also holds Local. A queued pull is reused for repeated requests. Running is synchronous. A claimed job is removed before execution so a failed mutation is never automatically replayed. The host must refresh the checkout after a queued run or failure.

Queue replies name the checkout and distinguish one active turn, several active turns and an earlier job. Repeating a waiting pull keeps its ID and original checkout label. The host holds queued messages in every affected checkout until its last Git job finishes or is removed, then starts them.

The local host claims the project before a worktree operation waits for an active commit. Creating, importing and removing worktrees wait for the previous operation. A conflicting branch switch, update, merge or conflict resolution reports that the project is busy. Commits and staging use the repository gate, shared by symlinks and other projects attached to the same checkout.

Simultaneous status requests can share a running read for the same project, placement and source list. The host removes the temporary marker before sending the result through the readers' open file descriptors. A branch switch or other locked Git operation detaches that read. Later callers always inspect the live checkout.

Git RPCs share eight slots per profile across host processes. Interactive file diffs and worktrees for new threads can take two more. A slot covers the serial Git commands in one request and is released on success, failure or process exit. Queue inspection stays available under load. An in-tree data directory bypasses this scheduling to keep lock files out of the inspected checkout.

The trusted application tool uses `host_carry_stamp` and `host_carry` to bind an approved file transfer to the reviewed contents and checkout identities. These functions are private to host integrations and have no RPC entry. The workspace stages the thread change before Git saves the edits and publishes it only after the destination matches the reviewed files. The host integration guide describes safety limits and recovery from a named stash.

The host's [copies after each turn](../../docs/git-worktrees.md#copies-after-each-turn) use `prepare_snapshot`, which reads the working files without a lock, and `save_snapshot`, which moves the private refs. Hold one gate for each conversation around `save_snapshot` and `thread_snapshot_with`. A hook can run while it is held. `thread_snapshot_with` also inspects, rebuilds or drops one repository's history. A rebuild always goes to a new, detached worktree under `rebuilt`. A submodule gets its empty folder, as in a new worktree. It waits three seconds for another Git operation, then says so. When Git fails after the folder exists, the error names the folder. With `onto` it starts from another commit, merges the patches that no longer fit and stops at the first conflict with the markers in place. Git runs the repository's own `merge.*.driver` for it, as in Werk. A changed file over 1 MB is named in its turn instead of being carried in the patch, and the rebuild reads it back from the repository. The history of each repository is in `snapshots/<thread digest>/<repository digest>`. Its manifest must match the live refs exactly before anything is replaced or removed. The one exception is a history whose refs are all gone: a new one takes its place. `save_snapshot` handles each repository on its own and returns a note for each one it could not save or record.

State lives under `<root>/gitops/`. The `projects`, `jobs`, `threads` and `fetch` directories hold JSON records keyed by digests. Thread records retain edit text, titles and busy flags, so keep this directory private. `worktrees/<id>` contains managed checkouts. `indexes` and `diffs` hold short-lived private files, `locks` serializes app operations by Git common directory and `watch.json` stores the watch fingerprint. Default-branch refresh is throttled for five minutes. A clean idle default branch fast-forwards only if `options.json` contains `{"autoPullDefaultBranch":true}`. The host should mirror the user's preference there.

- On Windows, the package looks for `git.exe` in the absolute folders of `PATH` and then in the standard install folders. It skips a `git.exe` inside the project or any other checkout. Git starts from that full path. Its `PATH` has its own folder, the system folders and then the user's `PATH`, so that credential, signing and LFS programs start. Workspace status and checkout identity use none of the user's settings, but they look for Git in the same folders. `windows_gh` finds the GitHub CLI in the same way.
- Paths inside the package use forward slashes, as Git prints them. Absolute folders in results are Windows paths with backslashes. File names relative to a checkout keep forward slashes. File names that Windows reserves, alternate streams and short names of `.git` are refused.
- On Windows, a carried file keeps the executable bit of Git's index and a file in a thread snapshot that of the last commit, because the disk has none. Carried edits accept the CRLF endings that Git converts when `core.autocrlf` or an attribute asks for it. At the destination, a text file gets the line endings that the Git settings ask for, as after a stash made by hand. They can differ from the ones it had. A carry refuses a file that has both CRLF and LF endings when Git would convert it. Git calls without the user's settings, such as the workspace status, run no LFS program. In a thread snapshot, Git adds the files itself, as on the other systems when a filter or a line ending applies. Private folders get their permissions from the folder that holds the profile.
- Only local, single-repository operations are included. The caller handles project discovery and multi-root aggregation. Cloud, issues, GitHub APIs, PRs and model-generated commit messages are outside this package.
- Git runs with structured arguments, noninteractive prompting, disabled filesystem monitors, and no inherited Git routing variables. As in Werk, every command that changes a repository runs the hooks of that repository: commit, stage, discard, stash, switch, worktree add, fetch, pull, push, merge, rebase, abort and the removal of a branch. This includes the automatic fetch and fast-forward of `checkDefaultBranch`, and the copies of a thread, which the host saves after every turn without an action of the user. They run as they do for Git in a terminal, with the rights of the user.
- In the code for the copies (`snapshot_*.blood`, `thread_snapshots.blood`), the commands that Werk also runs have hooks: `read-tree`, `update-index` and `write-tree` on the private index, the `update-ref` that moves or removes the refs, `push`, and for a rebuild `worktree add`, `read-tree`, `reset` and `apply`. Git itself runs `post-checkout` for a rebuild, so it comes from the source checkout, as in Werk. An exact rebuild checks the files after the hooks and fails when they differ. Commands that only this port needs, such as `fast-import`, the replay that verifies a history and its temporary trees, run none. A failed hook leaves the earlier copy. When Git was stopped but the refs had all moved, the copy counts as saved.
- Reads turn `core.hooksPath` off, so they run no hook from the hook folder. Hooks that the Git configuration names (`hook.<name>.command`, in newer versions of Git) run when Git starts them, as in Werk.
- A command with hooks gets the PATH of the user, because hooks often need programs such as `node`. An app without a terminal asks the login shell for it, and keeps the answer for ten minutes in `shell-path.json`. Entries that are relative, inside the checkout or in `node_modules` are left out. Git itself always comes from a fixed system folder. No other variable of the user is added, but Werk passes its whole environment.
- A hook has the same limit of two minutes as Git. Werk has no limit. When Git is stopped after the commit or the merge was complete, the result is kept and the error or the report says so. When it is stopped after it moved uncommitted work to the stash, the work is put back, or the error gives the stash commit. Git is killed together with the programs of its process group, so a hook that starts its own session can continue. A killed Git can leave a `.lock` file. The next command then fails, and the error explains that file.
- Repository and user Git configuration, credential helpers and configured remotes are trusted. Network methods operate on configured remotes only. A local transport is the only one exercised in tests.
- `pullChanges` follows the configured pull policy or defaults to rebase on divergence. It aborts a conflicting integration it started. `pullCurrent` follows the Werk worktree service's rebase with autostash and leaves conflicts for the caller. Dirty sync blocks on overlapping paths even when an automatic text merge might succeed. Inspect returned stash warnings before continuing.
- Branch switching and Git configuration may affect the entire repository. Other processes can still change files and refs while an app operation runs.
- Paths must be UTF-8. On Windows, a folder needs a drive path. Network shares and WSL folders are refused. Binary files omit textual previews. A branch batch reports a per-file error for a newline in a path. Text previews are capped at 16 MiB, conflict previews and untracked line counts at 2 MiB, and combined diff output at 64 MiB. The desktop opener uses `open`, `xdg-open` or Explorer. Its rejection paths are tested without launching desktop apps.

## Verification and upstream mapping

From the workspace root with the pinned compiler on PATH, use Bash or Zsh to run the package and its isolated host fixtures.

```bash
export BLOOD_NO_VERDICT_CACHE=1
"$PWD/scripts/build-queue.sh" blood --frozen check packages/gitops packages/host
"$PWD/scripts/build-queue.sh" blood --frozen lint packages/gitops packages/host
"$PWD/scripts/build-queue.sh" "$PWD/scripts/test-native.sh" packages/gitops \
  packages/host/git_{attribution,carry,copy,history,locks,place,queue,remote,safety,service}_tests.blood \
  packages/host/git_{shared,staging,status,thread_start,turns,update,waiting,watch,worktrees}_tests.blood \
  --timeout 180
```

Append `--release` to the test command to exercise optimized code. The Blood tests use temporary repositories, fixture-only Git identities and an empty environment with Git restricted to file transport. A bare origin and second local clone exercise branch, push, fetch and pull workflows offline. The [pairing table](../../parity/pairs/git.tsv) identifies the exact original and native tests and any differences in coverage.

The protocol reference is Werk's `packages/protocol/src/host-api/{ipc-channels,ipc,inputs,types}.ts`. Test cases are adapted from these sources under `packages/host`.

| Blood tests | Werk behavior and test sources |
| --- | --- |
| `git_tests`, `safety_tests`, `checkout_tests`, `parse_tests`, `status_tests` | `src/locate-file.ts`, `src/git/parse.ts`, thread handlers, `test/git-parse.test.ts`, `test/worktrees.test.ts` |
| `diff_tests`, `history_tests`, `transfer_tests`, `remote_tests` | `src/git/thread-git/local.ts`, `test/file-diffs.test.ts`, `test/branch-log.test.ts` |
| `index_tests`, `shared_tests`, `thread_commit_tests` | `src/git/thread-commit.ts`, `test/thread-commit.test.ts` |
| `worktrees_tests`, `integrate_tests`, `conflicts_tests` | `src/worktrees/worktrees.ts`, `src/worktrees/worktree-service.ts`, `src/git/conflicts.ts`, `test/worktrees.test.ts`, `test/worktree-service.test.ts`, and the stale-ID guard in `build/upstream/werk.patch` |
| `management_tests` | `test/worktrees.test.ts` and the local worktree removal case in `test/host-bindings.test.ts` |
| `jobs_tests`, `git_waiting_tests` | `src/git/git-queue.ts`, `test/git-queue.test.ts` |
| `git_locks_tests`, `git_status_tests`, `slots_tests` | `test/git-locks.test.ts`, `test/worktree-service.test.ts`, `test/git-host.test.ts` |
| `git_attribution_tests` | `test/commit-attribution.test.ts`, `src/handlers/thread-handlers.ts` |
| `copy_tests`, `git_copy_tests`, `git_thread_start_tests` | `test/worktrees.test.ts`, `test/worktree-copy-setting.test.ts`, `test/worktree-service.test.ts` |
| `merge_recovery_tests`, `git_place_tests` | `test/worktrees.test.ts`, `test/worktree-service.test.ts`, `src/sources.ts` |
| `ref_cache_tests`, `ref_update_tests` | `test/ref-cache.test.ts`, `test/git-ref-lock.test.ts`, `src/git/ref-cache.ts`, `src/git/git.ts` |
| `staged_diff_tests`, `thread_branches_tests` | `test/commit-message-handlers.test.ts`, `test/thread-branches.test.ts` |
| `branch_controls_tests`, `error_summary_tests`, `marker_tests`, `tab_diffs_tests`, `finished_tests` | Desktop tests under `apps/desktop/test` for source-control-action, stale-branch, the branch view in places, git-error, conflicts, tab-diffs and worktree-finished |

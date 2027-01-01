# Git and worktrees

BloodyWerk uses the local Git executable on macOS, Linux and Windows. Add a folder from the repository's primary checkout to the workspace and keep the application profile outside that checkout. Operations use the first attached folder. A subfolder keeps its relative position in a linked worktree. A project pointing directly at a linked checkout cannot use project-level operations to change the repository's primary checkout. On Windows, install Git for Windows in its standard folder.

## Choosing a checkout

A thread ID identifies its current checkout. A Place contains `projectId` and `worktreeId`. Use `null` for Local or a registered worktree ID for a named checkout. An optional `placement` must be `local`. A closed or unknown ID fails, including when a caller's working directory happens to be a valid repository.

The following examples show the JSON argument array passed to each method. Replace the example strings with IDs from `getWorkspace`.

| Method | Arguments | Effect |
| --- | --- | --- |
| `createWorktree` | `["project",{"branch":"feature","from":"main"}]` | Create a linked checkout and select its draft. The result includes `worktreeId`. |
| `resolveGitCheckout` | `[{"projectId":"project","worktreeId":"tree"}]` | Resolve the checked project folder in that worktree. |
| `syncWorktree` | `["project","tree",{"strategy":"merge","commit":false}]` | Bring in the base branch. `rebase` is also supported. |
| `swapWithLocal` | `["project","tree"]` | Switch both branches, transfer dirty changes using Git stashes and move each branch's threads with it. |
| `mergeWorktree` | `["project","tree",{"commit":false,"switchMain":false}]` | Merge into the local base or default branch, then attempt to close the source. |
| `removeWorktree` | `["project","tree",{"threads":"local","force":false}]` | Detach the checkout and move its threads to Local. `archive` also clears queued messages and releases their unused attachments. |

Creation also accepts an existing local or remote branch, an empty input for an automatically named branch, or `adopt` with an existing linked checkout path. Background worktree creation preserves the current selection. `listOutsideWorktrees`, `importWorktrees` and `deleteOutsideWorktrees` manage independent linked checkouts. Removing an adopted worktree only forgets its registration. Its folder and branch stay on disk.

**Check the entire result before retrying.** A `blocked` result describes a required commit or Local branch switch. Reissue the operation with `commit` or `switchMain` enabled only after confirming that choice. `commit:true` permits a work-in-progress commit of outstanding changes. `conflicts` identifies unresolved paths. Use `getConflicts`, `resolveConflict`, `finishConflicts` or `abortConflicts` in the affected Place. Check `warnings` for retained stashes, unmerged branches, or a merged source that could not be closed.

## Watching a checkout

Call `watchCheckout([threadId])` or `watchCheckout([place])`, then call `pollCheckout([])` from any host working directory. A true result means the checkout or its contents changed since the last successful poll. Concurrent polls share one notification. While a poll is running, other polls return false immediately. A thread watch follows its current workspace assignment, including a move back to Local. A watch on an explicit Place fails if that worktree closes. Use `unwatchCheckout([])` to stop watching, or start a new watch to replace the current one. Each local profile holds one watch.

## Carrying edits with a thread

Switching a thread normally leaves its edits in the original checkout. The worktree approval card can request that the reviewed files come along. This option is available only through explicit approval of a local switch or creation. The host checks the running thread, both checkout identities, branch tips, staged entries and working file contents again before moving anything. Other active turns or Git jobs on either checkout block the move.

Carry supports up to 200 ordinary files with up to 64 MiB of working data, including binary, staged, unstaged and untracked changes. It requires a clean destination, a fully visible index and a complete list of edits inside the project. Files changed on both branches, ignored-file collisions, links, incomplete index entries and Git filters that transform file contents can require manual handling. Ignored files stay in place.

Git saves the edits as a named `werk-carry-…` stash and applies the recorded commit with `--index`. The thread moves only after the host verifies the destination. **The backup remains in the shared stash list even on success.** The result identifies its commit. Inspect it with `git stash list --format='%H %gs'` and `git stash show --include-untracked <commit>`. If application fails, the host attempts to restore the original files only when the source still matches the original clean checkout. Inspect both folders before recovering anything manually. A failed application may leave partial changes in the destination. A new worktree made for the move remains available.

## Copies after each turn

After every finished turn the host saves a copy of the conversation's files in the repositories it works in. A turn stopped by closing the window gets one too. The copy includes staged, unstaged and new files. It leaves out ignored files, including those the person ignores in every repository, and the names on Werk's own list: `.env`, `.env.*`, `*.pem`, `*.key`, `*.p12`, `id_rsa*`, `id_ed25519*`, `.npmrc` and `.netrc`. No message says that such a file was left out. Every other name is in the copy, also one that can hold a secret, such as `prod.env`, `credentials.json` or `.git-credentials`. Ignore these files in Git to keep them out.

- `refs/rokura/<thread>` is the newest copy. Its parent is the commit the checkout was on.
- `refs/rokura-turns/<thread>/<turn>` keeps the copy from each turn that changed something. `git diff refs/rokura-turns/<thread>/3 refs/rokura-turns/<thread>/4` shows what turn four did, and `git restore --source=refs/rokura/<thread> -- path` brings back one file.

The copy never changes a branch, HEAD, the index, the stash or a working file. It uses a private index in the application data folder. Commits, pulls, branch switches and an unfinished merge between turns need no action. A conversation in Local shares the project's folders, so its copy holds whatever was there at the end of the turn. A project with several repositories gets one copy in each, under the same turn number.

A detached process saves the copy, so the next message and other Git actions do not wait for it. `turnHistoryMB` limits the saved changes of a conversation. Older turns are folded together above the limit. With zero only the newest copy is updated, and turns already recorded stay. A changed file over 1 MB is named in its turn, and the turn's ref keeps its contents. When the changes of a turn are too large to record, the newest copy is still saved and the next turn is compared with the last recorded one. Deleting a conversation deletes its copies, without waiting for a fetch or sync in progress. Filters, hooks or replacement objects added later do not prevent that, and neither does a new branch without commits. If all of a conversation's refs were deleted by hand, the next turn starts a new history. If only some changed, the app leaves them alone and saves nothing there. A failure never reaches the turn. The last one is in `workspace/last-git-error.json` with the event `threadSnapshot`.

There is no copy of a repository without commits, or of a checkout with more than 50 MB of uncommitted files. An untracked repository inside the checkout is skipped. When two folders of a project are worktrees of one repository, only the first is copied. A problem in one repository does not hold back the others. A partial clone is copied without downloading anything. A file with a content filter, such as git-crypt or Git LFS, is stored as `git add` would store it, with the person's own Git configuration. Its plain contents are not in the copy. As in Werk, filters (`filter.*`) and hooks named in the configuration (`hook.*`, Git 2.54 and newer) do not stop a copy. Git can run such a program, without an approval, while the host saves or rebuilds a copy. A rebuild on another commit also runs the merge programs of the repository (`merge.*.driver`) without an approval.

Copies stay on this computer. With **Push thread snapshots** on in Settings (`pushSnapshots`, off by default), the host also replaces the newest copy, `refs/rokura/<thread>`, on the repository's `origin` whenever it changes. Everyone who can read that repository can then fetch these files, including uncommitted ones, and the unpushed commits below them. A `pre-push` hook does not run for this push, and submodules are not pushed. When the push fails, the copy stays on this computer and the reason is in `workspace/last-git-error.json`. Turning the setting off, or deleting the conversation, does not remove what was already pushed. `git push origin --delete refs/rokura/<thread>` does.

## Busy turns and Git jobs

Running turns and pending approvals hold their checkouts. A sync waits for its own checkout, a pull waits for Local, and a named merge holds both. Operations sharing a checkout run in request order. An unrelated worktree can proceed. Repeated waiting pulls share a job ID. Swap and removal fail if a required checkout is busy or has earlier work.

- A queued response includes `queued.jobId` and `queued.busy`. The count can be zero if an earlier job is holding the place.
- `getWorkspace` exposes `gitJobs`. `listGitJobs(["project"])` also reports running claims. A named merge includes `also:[null]`. Messages for an affected checkout remain queued while any job holds it.
- `gitJob(["job","run"])` looks up the ID in the authenticated workspace. It can request cancellation of a real host turn or pending approval. It waits for live turns to finish and cannot bypass an earlier job or cancel another project's turns. `gitJob(["job","remove"])` cancels a waiting job.
- Finishing a persistent host turn or canceling an approval checks the queue. Execution is synchronous in the processing host. There is no separate scheduler. When the last job of a checkout ends or is removed, the host starts the messages it was holding, including those of idle threads. Each one runs in its own detached command process. After an interruption, inspect the repository and remaining jobs before requesting another run. A claimed operation is dequeued before execution to avoid automatic replay.
- `listGitJobOutcomes(["project"])` returns recent `{job,result,error}` rows, oldest first. Check both `error` and the result's `blocked`, `conflicts` and `warnings` fields. Each project keeps up to 100 rows and about 4 MiB, retaining at least the latest outcome. This is a polling interface.

## Changes and safety

The host refreshes busy and edit evidence from the workspace log, including threads outside the sidebar page. It separates Local and named histories, ignores archived edits, and uses successful file-tool calls. `setGitThreads` is internal. Read `getSharedChanges` before selective staging or committing. The default `own` choice separates edits only when replay explains the entire file. An inseparable file is included whole. Choose `skip` to omit it. Discard skips known shared files.

`checkDefaultBranch` mirrors only `autoPullDefaultBranch` from settings. Automatic fast-forward requires an idle, clean default branch with no earlier Local job. Explicit fetch, pull, push and some branch operations can contact configured Git remotes. Use trusted repositories, remotes, Git configuration and saved scripts. Git runs without interactive prompting or native repository hooks. Commit signing stays on where the repository asks for it. A refused signature is reported as such, and a merge refused that way returns Local to its branch with its uncommitted work.

A managed removal checks ownership, active turns, tracked and untracked files, and project folders. Files that Git ignores do not stop it, and they are deleted with the folder, as in Werk. Move each one that you want to keep. The automatic cleanup of archived conversations keeps a folder that has ignored files. **Force can destroy local work in a managed checkout.** An archive hook runs before deletion. The host rechecks the checkout and project bindings afterward. A successful merge also requires the merged source tip to remain reachable from its destination before closing. The host stages the registry and workspace index before deleting a managed folder. A successful close moves or archives the threads, updates group membership and selection, and publishes one workspace index replacement. The host then retires terminals for the closed Place and sends a `thread:archive` notification for each newly archived conversation. The Git repository and workspace are separate stores. A system crash or storage failure between writes can require manual inspection.

Optional application hooks include `worktree:create` for new managed checkouts, `worktree:archive` before managed removal, `worktree:land` in Local after a successful merge, and `git:commit` after an explicit commit. Commit metadata is passed as `WERK_COMMIT_HASH`, `WERK_COMMIT_BRANCH`, `WERK_COMMIT_SUBJECT` and, when available, `WERK_THREAD_ID`. The corresponding `LOOP_` aliases are also available.

The local path supports one repository per operation. It does not aggregate multi-root repositories, provision cloud worktrees, check out pull requests by number, copy ignored files into new worktrees, or generate commit subjects with a model. Independent Git clients can change files and refs outside the host's locks. The [Git provider reference](../packages/gitops/README.md) describes checkout diffs, staging, logs, conflict choices and path limits.

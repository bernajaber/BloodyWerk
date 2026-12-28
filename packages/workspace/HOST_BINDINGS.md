# Host bindings for an account store

Use this adapter inside an authorized account backend. Supply the account and host identity from the authenticated storage context. Check that identity again before a write. The adapter accepts trusted Werk records as JSON strings. It never opens a path, contacts a server, grants workspace access or changes the native file store.

Keep the ordinary portable sync and restore route separate. It discards host paths and keeps local settings, selection and independent offline histories. These binding functions can preserve local paths. They are unsuitable for an untrusted import. Only pass approved project metadata. Extra metadata, including cloud checkout paths, survives the round trip.

## Write a local workspace

Call `workspace.split_host_project(project, host_id)?` for each joined project. Commit both strings from the returned `SplitProject` in one account-scoped transaction.

| Collection | Key | Contents |
| --- | --- | --- |
| `projects` | Original project ID | `split.project` keeps folder IDs, names and repository metadata. Local folder paths and local worktree `repoRoot` and `path` fields are removed. Cloud worktree paths stay in the project. |
| `hostBindings` | `hostId:projectId` | `split.binding` contains this host's private paths, with local checkouts in repository order. |
| `selection` | `hostId:selection` | Call `workspace.host_selection_key(host_id, id)?` to prefix the ID on every put, delete, order entry and expected-revision key. |

For example, a private binding for a folder and one local worktree looks like this.

```json
{
  "id": "mac:api",
  "hostId": "mac",
  "projectId": "api",
  "sources": {"source-1": "/work/api"},
  "worktrees": {"worktree-1": [{"repoRoot": "/work/api", "path": "/work/feature"}]}
}
```

Deleting a project also deletes the current host's binding under `workspace.host_selection_key(host_id, project_id)?`. Keep other hosts' bindings and selections isolated. Never publish a joined local view as a shared project. Use a transaction that detects changes to the records used to build the write.

## Load and repair

Read the ordered account projects and this host's bindings at a single revision. All operations here that can fail return `workspace.BindingError { message }`.

```blood
let view = workspace.join_host_projects(host_id, data_dir, projects, bindings)?
let selection = workspace.host_selections(host_id, selection_rows)?
```

The last two arguments of `join_host_projects` and the final argument of `host_selections` are `Vec<str>`, one JSON object per row. The latter returns the matching rows with local IDs restored. `view.projects` preserves project order. An unbound local folder has an empty path. An orphaned ID can rebind by basename only when there is exactly one distinct matching path. Duplicate folders retain the first ID, carrying over a missing path and repository identity when possible.

Use an absolute `data_dir` to expand `$data/` and relocate managed `worktrees` and `bots` under sibling `n8n Loop` or `Rokura` directories. Pass an empty string to disable relocation. The path conversion is lexical, so the storage layer must still enforce its usual filesystem checks before opening a path.

If `view.repair_pending` is true, write `view.project_repairs` to `projects` and `view.binding_repairs` to `hostBindings` together. Both are vectors of JSON rows for upsert. Check the read revision in that transaction. Leave the local view usable on a conflict or storage error, and retry by reading a new snapshot on the next load. A clean read produces empty repair vectors.

Binding rows may carry a numeric `rev`. Repair rows retain it, including after deduplication. Project and selection rows retain their own revisions. For a records backend with a guarded snapshot, read `projects`, `hostBindings` and `selection` from the same snapshot. Commit project and binding upserts with snapshot checking enabled. Leave ordering and deletion lists empty on repairs. A revision field on its own cannot protect against concurrent writes.

Alternatively, implement the Blood service `workspace.HostBindingStore` and call `workspace.load_host_projects(host_id, data_dir)?`.

* `read(host_id)` returns `workspace.HostBindingSnapshot { revision, projects, bindings }`. Use an opaque string revision that covers both collections. An empty string makes repair read-only.
* `repair(host_id, revision, projects, bindings)` checks the revision and upserts the supplied repair rows atomically. Return true only after commit. A conflict or a failed transaction returns false.

The service wrapper tries at most one write per load. Its returned `repair_pending` indicates whether any work remains after the attempt.

## Merge owner-approved records

`workspace.merge_project_record(incoming, existing)?` adds missing sources, repository metadata, local paths, worktrees, bot IDs and cloud configuration to an existing record with the same ID. It returns `.None` when nothing changes.

`workspace.preserve_project_paths(incoming, existing)?` keeps the incoming membership and ordering while restoring missing local paths by ID or, for a remapped folder, by name. Omitting `existing` only folds duplicate folders. Neither operation changes storage. Split a joined result before committing it.

## Joining an existing repository

After the user selects one local folder, call `workspace.plan_host_checkout(host_id, data_dir, snapshot, workspace.HostCheckout { name, folder })?`. Supply a fresh `HostBindingSnapshot` from the same account snapshot as the selection. This operation checks only the chosen folder. On macOS and Linux it reads the repository's local origin and default branch without network access, global Git configuration or credential helpers. Git origins with local paths, unsupported spellings or nonstandard ports provide no cross-host identity. Windows currently creates the local folder project without Git discovery.

A single unbound, non-bot source with the same network identity retains its project ID, source ID and project name. A second matching unbound source makes the choice ambiguous and fails the operation. A different repository produces a new project.

Commit the returned `projects` and `bindings` vectors as upserts together with the single prefixed `selection` row, guarding the snapshot. The vectors include any necessary repairs. Discard the result and reread after a conflict. The singular `project` is the local view to present after commit. Never publish that field in the account's project collection.

## Single writer for a shared conversation

Provide a `workspace.HostThreadStore` tied to one authenticated account. Its `host_id()` is the current computer's trusted ID. Its `metadata(id)` returns the current thread row. Its `commit(change)` must reject a foreign host, an absent parent project, a duplicate insert, a conflicting lease or a changed source row. Recheck these conditions in the transaction that writes the conversation.

* `workspace.create_host_thread(project_id, first_message, model_id)?` stamps the new owner. Its `HostThreadWrite.expected` is the JSON string `null`.
* `workspace.host_thread(id)?` reads metadata on either computer. `workspace.append_host_journal(id, entry)?` and `workspace.save_host_thread(id, data)?` require the owner and pass the complete previously read metadata in `expected`. The first guarded write to a legacy row without an owner records one.
* `workspace.fork_host_thread(id)?` creates a blank thread owned by the calling computer. To carry over completed turns, supply the count and a previously cut `workspace.HostThreadData { history, events }` containing those turns. The source is the expected row. Keep it intact when inserting the new metadata and conversation.

`HostThreadWrite.metadata` identifies the destination. The `action` is `.Insert(data)`, `.Save(data)` or `.Append(entry)`. Data holds vectors of JSON objects. A journal entry must have an `events` array. An owner mismatch raises `workspace.NotThreadOwner { thread_id, owner }` before commit. Invalid rows and unsuccessful commits raise `workspace.BindingError`. The adapter supplies the checks and shapes. A storage layer still has to implement the transactions, leases and account isolation.

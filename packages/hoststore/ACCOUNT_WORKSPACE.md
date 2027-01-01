# Use a shared account workspace

A trusted host can attach an explicitly selected `hoststore.Storage` to its local workspace. The shell owns account authentication, machine identity and storage lifetime. Keep the adapter inside that shell. Ordinary host startup, RPC calls and portable exports continue to use their own stores.

## Open an adapter

For `host.StoredHost`, call `server.account_workspace(store)?` while the host is open. It uses the machine ID persisted by `hostdata` and the durable data directory. For `host.PortableHost` or `host.CatalogHost`, call `server.account_workspace(store,machine_id)?` with a stable ID supplied by the shell.

A standalone integration can use `hoststore.account_workspace(store,machine_id,data_dir)?`. Supply an absolute local data directory. Keep the account, machine ID and paths out of untrusted request parameters. Discard the adapter when the shell closes. Reopen it after a profile switch. A handle from an earlier activation can still inspect its old storage, but any writes through it will fail.

~~~blood
let account = server.account_workspace(store)?
let adopted = account.checkout(workspace.HostCheckout { name:"Notes",folder:folder.clone() })?
let project = bw.text(adopted.project,"id")
let row = account.create_thread(project,"Plan")?
let thread = bw.text(row,"id")
account.append_journal(thread,r#"{"kind":"step","events":[]}"#)?
let saved = account.thread(thread)?
~~~

The example assumes a live stored host, a trusted checkout path and an enclosing function that propagates storage and workspace errors.

## Projects and selections

- `view()` reads the shared project definitions, joins only the current machine's bindings and returns its selections. A repair commits both halves under a revision check. If `repair_pending` is true the view remains usable. Read it again to retry.
- `checkout(input)` inspects the selected local folder. A matching repository can adopt an existing shared project. The project, private paths and machine selection are committed together. A concurrent change rejects the entire edit. Refresh the view before retrying.
- `hoststore.AccountBindings(account)` also provides `workspace.HostBindingStore` for callers of `workspace.load_host_projects`. Its repair callback recomputes the exact edits against the supplied revision.

## Conversations

`thread(id)` returns the stored metadata, committed history and events, and running journal. It checks the metadata again after reading the conversation. Retry a revision conflict from a fresh read. Hidden bot threads and threads whose parent project disappeared are unavailable.

`create_thread(project,first_message,model)` and `fork_thread(id,turns,cut)` return the new metadata. Read `thread(id).metadata` to obtain the stored revision. An empty fork starts with an independent conversation. To inherit turns, supply the cut history and events in `hoststore.ThreadData`. The event count must match the requested number of completed turns. Forking rebinds event session IDs and leaves the original journal with its owner.

Only the owner may call `append_journal(id,entry)` or `save_thread(id,data)`. A different machine receives `workspace.NotThreadOwner` and can read or fork the conversation. A legacy thread without an owner is claimed by its first successful write. A conflicting lease prevents that claim. A normal save replaces history and visible events while preserving the running journal and lease.

The file backend stages both changes under the account lock before publishing a durable intent. The PostgreSQL backend uses one transaction. A rejected edit leaves the previous metadata and conversation available together. After a storage error, reread both before deciding whether an append needs another attempt.

## Recover interrupted turns at startup

Call `server.open_account(store)?` once when a stored host starts. A portable or catalog host also needs the machine ID. A standalone integration can use `account.open_conversations()?`. The result keeps the adapter in `account` and adds recovery.

- Opening releases the leases that this machine ID still holds. They can only come from its previous process. Pass `shared_writer: true` when several processes use one machine ID. A live lease then stays with its holder.
- A thread with an unfinished journal and no live lease gets `interrupted: true` in its metadata. Its conversation is not changed yet. The journal of a turn that was already saved whole is cleared. A flag that remained on a finished turn is removed.
- `load(id)` and `event_tail(id,limit)` first close the interrupted turn when this machine owns the thread. During a live lease they return only what is saved and keep the journal. No result is cached, so a released lease is noticed on the next read.
- `next_check()` gives the time to look again at threads that another holder was still writing. Call `check_leases()` from the shell's loop at that time. Each outcome tells whether the turn was interrupted or had finished. Nothing runs in the background.

## Leases and journal completion

Call `owns_thread(id)` to check whether this machine is the recorded owner or the row still has no owner. A missing, hidden or unreadable row returns false. Each write checks ownership again.

- `acquire_thread_lease(id,ttl_ms)` acquires or renews the local machine's lease. A live peer lease returns false. A different recorded owner raises `workspace.NotThreadOwner`. Zero and overflowing durations are invalid.
- `thread_lease_owner(id)` returns an optional machine ID. Expiry is measured in Unix milliseconds. The holder can renew before expiry or call `release_thread_lease(id)` after the write. Releasing an absent lease is harmless.
- When saving history that includes the journal, keep the `journal_version` from `thread(id)`. After a successful save call `clear_journal(id,.Some(saved.journal_version))`. A newer append, recovery or clear changes the journal version and a stale clear fails. Reread and reconcile those entries before retrying. The one-argument form clears the current journal, so reserve it for an intentional discard.

A journal clear leaves saved history, events, metadata and leases intact. These helpers use the identity attached by the shell. They cannot assign a different owner.

## Check a local session

Use `server.check_account_turn(store,id)?` for a stored host. A portable or catalog host also needs the shell's machine ID as in `server.check_account_turn(store,machine_id,id)?`. This optional in-process check inspects a local session before the shell attempts to run it.

The check first reserves the thread for up to 45 seconds. A live lease on either machine rejects the attempt. The host then resolves this computer's local folders or worktree checkouts and checks the selected model against the saved picker IDs. It avoids provider connections and the credential vault. Both successful and failed checks release their own reservation. A delayed check cannot release a newer lease.

The result describes the local folders, selected model ID and observed ownership. It grants no permission to run a model or write another machine's thread. A runner must still verify its provider connection, recheck ownership and acquire a write lease. To work independently on another computer, make a fork.

For a custom shell, `account.reserve_start(id)?` returns a linear `hoststore.AccountStart`. Consume it exactly once with `hoststore.AccountStart.finish(move reservation)?` on every exit path, including a failed check. Treat false as a stale or expired result.

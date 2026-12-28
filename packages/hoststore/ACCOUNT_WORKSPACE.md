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

## Leases and journal completion

Call `owns_thread(id)` to check whether this machine is the recorded owner or the row still has no owner. A missing, hidden or unreadable row returns false. Each write checks ownership again.

- `acquire_thread_lease(id,ttl_ms)` acquires or renews the local machine's lease. A live peer lease returns false. A different recorded owner raises `workspace.NotThreadOwner`. Zero and overflowing durations are invalid.
- `thread_lease_owner(id)` returns an optional machine ID. Expiry is measured in Unix milliseconds. The holder can renew before expiry or call `release_thread_lease(id)` after the write. Releasing an absent lease is harmless.
- When saving history that includes the journal, keep the `journal_version` from `thread(id)`. After a successful save call `clear_journal(id,.Some(saved.journal_version))`. A newer append, recovery or clear changes the journal version and a stale clear fails. Reread and reconcile those entries before retrying. The one-argument form clears the current journal, so reserve it for an intentional discard.

A journal clear leaves saved history, events, metadata and leases intact. These helpers use the identity attached by the shell. They cannot assign a different owner.

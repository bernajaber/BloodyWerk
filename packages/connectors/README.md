# MCP connectors

This package ports the host-facing parts of Werk's `packages/mcp` to Blood 0.0.25. Production code depends on the standard library and the workspace's `bw` package. It uses the system curl executable for TLS and HTTP. The connector never evaluates shell strings.

## Host API

`methods()` returns `["mcp","mcpCatalog","takePendingMcpInstall"]`. The entry points below return the shared JSON envelope `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}` and have no escaping failures.

| Entry point | Result |
| --- | --- |
| `call(name, args, root, cwd)` | The RPC result. Pass `args` as a JSON array string. |
| `prepare(root, cwd, config_path, ephemeral, policy)` | An array of verified descriptors with `namespace`, `tool`, `description`, `inputSchema` and `access`. |
| `prepare_run(root, cwd, config_path, policy, stop)` | Ephemeral discovery with a shared `std.sync.Atomic<u32>`. Start it at zero and store one to stop all concurrent probes. The next run needs its own flag. |
| `prepare_assigned(root, cwd, policy, servers)` | Persistent discovery for an exact `Vec<str>` of server names. An empty vector retires the old grants and returns an empty array. |
| `document_call(store, request, saved = [])` | Account settings with a host-supplied `McpDocument`. Pass a single request object and the names of available account variables. |
| `account_document_call(store, request)` | Account settings with `McpDocument` and `AccountVariables`. The host owns variable names, the dedicated n8n base URL and retirement of unused names. |
| `invoke(root, cwd, config_path, ephemeral, policy, server, tool, input)` | The successful MCP call result, including its content blocks. Pass `input` as a JSON object string. |
| `invoke_cancellable(root, cwd, config_path, ephemeral, policy, server, tool, input)` | The same checks with a live host cancellation signal. |
| `tool_identity(root, cwd, policy, server, tool, input, config_path = "", ephemeral = false)` | Check a grant locally. Returns only `client`, `access` and an opaque `binding`. Provider detection uses the resolved HTTPS origin, including aliases and explicit authorization headers. An ephemeral call requires the run manifest and bypasses persistent settings. |
| `invoke_bound(root, cwd, policy, server, tool, input, binding, config_path = "", ephemeral = false)` | For operations outside a conversation, require the original binding at entry and again after discovery before dispatch. |
| `invoke_with_questions(root, cwd, policy, server, tool, input, binding)` | A bound persistent call outside a conversation with a host-supplied `GoogleQuestions` callback. Only the supported Google origins advertise a choice form. |
| `ask_write_review(root, cwd, request)` | Preview a configured persistent write on an unassigned interactive `ask` turn. Returns an exact `mcp` action with `approvalKey`. |
| `invoke_ask_write(root, cwd, request, approved)` | Consume the approved action once. Recheck the live tool, credentials, configuration and request before sending. |
| `content(root, cwd, server, request)` | One granted content operation. The JSON action object omits `name`. |
| `remote_skills(root, cwd, only, excluded = [])` | Static skill summaries. `only` is JSON `null` for all or an array of server names encoded as JSON. An empty array selects none. `excluded` is a `Vec<str>` of denied servers. |
| `skill_review(root, cwd, name, file, approvals, cache)` | A version-bound review card or null when already approved. |
| `remote_skill(root, cwd, name, file, approvals, mut cache)` | Verified UTF-8 instructions or a declared supporting file. Use an empty `file` for the main document. |
| `management_review(root, cwd, project, input, worktree = "")` | A review card for a change or repair, or null. Supply the selected project and worktree IDs. |
| `management(root, cwd, project, input, approved, worktree = "")` | A sanitized inspection result or the outcome of a reviewed change. Pass the host's original card or JSON null and the same checkout identifiers. |
| `review_n8n_token(root, cwd, project, input, original, disabled, worktree = "")` | A user-selected revision for a pending curated n8n add. Only the bundled token template is available. The host must present and approve the new card. |
| `startup_context(root, cwd, selected = "null")` | Recognized startup, authorization and trust guidance for the current checkout and selected servers. |
| `session_namespaces(root, cwd, selected = "null")` | The current names of verified namespaces in the checkout. A JSON array can narrow the discovery assignment. |
| `sign_in_client(root, cwd, name)` | The last recognized provider label for display. A label survives changed files until the next discovery or checkout close. Check tool identity separately before dispatch. |
| `follow_review(root, thread, input, stop, writes)` | Review a follow or unfollow. `input` omits `action`. `stop` and `writes` are Booleans. |
| `change_follow(root, thread, input, stop, writes, approved)` | Recheck and apply the proposal with its opaque `approvalKey`. The returned `worker` ticket is host-only. |
| `follow_list(root, thread)` | Approved projections and their active or paused state. |
| `follow_reply_review(root, thread, server, tool, args, user_text)` | A current-item review card or null for an unrelated tool call. |
| `invoke_in_thread(root, cwd, policy, thread, server, tool, args, user_text, approved, binding = "")` | Invoke a discovered persistent tool and enforce reply checks again. Pass the complete accepted reply card or JSON null. Supply the binding for the original arguments when the host requires an identity check. |
| `queue_install(root, link)` | A validated desktop install proposal. This internal adapter has no RPC channel. |

Arguments are strings unless specified. `ephemeral` is a Boolean. Create a `SkillCache` with `skill_cache()` and pass verified version IDs as `approvals: Vec<str>`. Supply absolute paths for the private application state directory `root` and active checkout `cwd`. The host resolves project and worktree IDs, checks caller permissions, filters subagent writes, and supplies the same policy it used for discovery. For an ephemeral turn, give that run its own private state directory. Resolve a CLI manifest relative to the invoking directory before changing directories. A relative path passed directly to the adapter resolves under `cwd`.

The host supplies `std.sys.Fs`, `std.sys.Env`, `std.sys.Clock` and `std.sys.Process`. The RPC wrapper also needs `std.sys.Net` and `std.sys.Random`. Discovery needs `std.sys.Random`, `std.os.Libc` and `std.tasks.Tasks`. Use `std.tasks.Tasks = std.tasks.PoolTasks` for concurrent startup. The manifest opts into FFI for the standard library's stderr diagnostic. A dependent executable must allow this dependency with `allow_ffi: true`. The desktop queue needs only `std.sys.Fs`.

`ContentServices` is internal shorthand for the four base services plus `connectors.Cancellation`. Supply a `cancelled() -> bool` implementation for interruptible calls or `connectors.Uninterrupted` for a bounded call without a host signal. Transport reads check the signal at intervals of at most 100 ms. `management` also needs `std.sys.Net` and `std.sys.Random`. `change_follow` needs `std.sys.Random`. `valid_app_input(input) -> bool` is a pure shape check used before recording an application call. It grants no access.

The worker and both reply APIs use `connectors.FollowSink`. Its `allowed(thread, input)`, `idle(thread)` and `deliver(thread, update)` callbacks return Booleans. Delivery must hold the thread lease and return true for an already appended key. `follow_notes(root, thread)` uses the same services and returns a JSON array string without an envelope. The filesystem helpers `followed_threads(root) -> Vec<str>`, `follow_workers(root, thread) -> Vec<str>`, `follow_removed(root, thread, id) -> bool` and `remove_follows(root, thread) -> bool` support recovery, cancellation and deletion. `follow_worker(root, thread, id, generation) -> bool` runs one saved ticket with the sink and cancellation signal. These internal functions add no RPC channels.

### RPC tuples

The `mcp` channel takes one request object and returns a server view. Add `projectId` and optionally `worktreeId` to select the current checkout. Without a project, the view covers global settings. For example, these are complete argument arrays for three separate requests.

```json
[{"type":"mcp.save","name":"issues","config":{"url":"https://issues.example.invalid/mcp","headers":{"Authorization":"Bearer ${ISSUE_TOKEN}"},"tools":{"get_issue":{"access":"read"}}}}]
```

```json
[{"type":"mcp.list","projectId":"my-project"}]
```

```json
[{"type":"mcp.trust","projectId":"my-project","files":[{"file":"/checkout/.mcp.json","hash":"<exact SHA-256 from untrustedFiles>"}]}]
```

| Request type | Fields and behavior |
| --- | --- |
| `mcp.list` | Optional `projectDirs` array for a draft. Returns settings, status snapshots, approval cards, problems, saved variable names and imported client names. |
| `mcp.save` | `name`, `config`. Adds or replaces a global entry. |
| `mcp.setDisabled` | `name`, `disabled`. Updates the global entry. |
| `mcp.remove` | `name`. Removes a global entry. |
| `mcp.trust` | `projectId`, `files` and optional `projectDirs`. Checks every path and hash before recording any approval. |
| `mcp.restart` | `name`. Probes a trusted, enabled server with explicit grants and returns the permitted tools in that response. |
| `mcp.setSecret` | `name`, `value`. Stores a variable in the OS keyring. A null or empty value deletes it. |
| `mcp.importClients` | `file` contains the selected JSON file's text. Accepts Google Desktop format or named Google, GitHub, Slack, Asana and HubSpot registrations. |
| `mcp.signIn` | `name`. Renews a saved grant or waits for an interactive OAuth flow, then verifies the authenticated connection. |
| `mcp.cancelSignIn` | `name`. Invalidates a pending attempt, including a late token response. |
| `mcp.signOut` | `name`. Cancels pending sign-in and removes the saved local OAuth grant. |

`mcpCatalog` takes `[{}]` for the 30 curated entries, `[{"query":"jira"}]` for ranked search, `[{"id":"github"}]` for an exact entry, or `[{"url":"https://…"}]` for a bundled icon. Seven icons are bundled. `[{"discoverN8n":"localhost:5678"}]` reads protected-resource metadata from loopback only. Any suggested HTTPS base requires confirmation. The suggestion itself is never contacted. Setting `BLOODYWERK_MCP_REGISTRY_URL` to an approved base enables public registry searches at `/v0/servers` for queries of at least two characters. Registry entries are unverified suggestions. Search never executes a package or loads a remote icon.

Registry installation by id requires a previous search against the same configured base. A private bounded cache stores at most 100 searches and ten entries per search, expiring after ten minutes or one minute for failures. It stores digests of queries and the registry base.

`call` finishes the registry lookup before returning. To display local results immediately, create a `catalog_source(root)` and pass it to `catalog_snapshot(source, query)`. The snapshot returns the curated matches and any cached results. It queues uncached searches only when a registry is configured. A host worker can call `refresh_catalog(source)` to run one queued search and update the view when it returns true. Release the source with `close_catalog_source(move source)`. Use `document_catalog(store, query)` for an account document. It respects the document's local transport setting. `n8n_settings_url(input)` returns the instance's MCP settings link without opening it.

`call_with_icons` accepts the same arguments as `call` for `mcp.list` and `mcpCatalog`. It consults the host's `CatalogIcons.lookup(url)` cache only for eligible URLs without a bundled icon. The cache must return a supported raster data URL or an empty string. `icon_site(url)` and `icon_links(html, base)` are pure helpers for deriving a site name and ranking supplied link metadata. The host controls any retrieval and must validate destinations independently.

For an existing push transport, keep one `event_streams()` value per connection. Supply `EventTransport` to `send_event(mut streams, message)` and `receive_event(streams, message)`. The observer associates each active notification with the original event name and arguments. It forwards all messages to the existing handler even if a listener fails. Call `abort_event(mut streams, id)` with the JSON request identifier when the stream is cancelled. These helpers never start a second stream.

`takePendingMcpInstall` takes `[]` and claims the latest queued `{"name":"…","url":"…"}` once, returning `null` when empty. The queue is a private file. On macOS and Linux the desktop passes a link from a second launch over a local socket and keeps it in memory, so it only claims a file that an earlier version left. On Windows a second launch uses the file. Pass an install link as a quoted desktop argument, for example `BloodyWerk -- 'werk://mcp/install?name=docs&url=https%3A%2F%2Fdocs.example.invalid%2Fmcp'`. Legacy `loop://mcp/install` links also work. A missing or blank name defaults to a slug derived from the hostname.

The first valid link in each launch opens a proposed HTTP server in the library. When a window of the same profile is already open, a later launch passes the proposal to it and quits. That window comes forward. The proposal can have any `http` or `https` address, and the editor checks it again when you save. The window keeps an active manual edit or confirmation in place until the user finishes it. Review the full address and choose **Review installation** to continue. Receiving a link never installs a server, connects to it or grants tools. Enter secrets separately and keep them out of launch arguments.

## Configuration and permissions

**No explicit tool grants means no provider tools.** This applies to catalog and manually added servers alike. Use the exact native tool names from the server's documentation. Server annotations, aliases and wildcards cannot authorize a call. For example, a trusted run manifest can contain the following.

```json
{
  "mcpServers": {
    "issues": {
      "url": "https://issues.example.invalid/mcp",
      "headers": { "Authorization": "Bearer ${WERK_MCP_ISSUES}" },
      "required": true,
      "timeoutMs": 5000,
      "tools": {
        "get_issue": { "access": "read", "required": true },
        "add_comment": { "access": "write" }
      }
    }
  }
}
```

A stdio server replaces `url` and `headers` with `command`, optional literal `args` and optional `env`. For example, use `"command":"/opt/bin/issues-mcp","args":["--stdio"],"env":{"TOKEN":"${WERK_MCP_ISSUES}"}`. The process receives just the configured environment. Project and ephemeral commands start beside their defining files. Global commands start in the host's absolute home directory, falling back to the settings directory when HOME is unavailable.

A headless run connects once to each server in its manifest. Discovery opens the connection, later calls reuse it and the end of the run closes it, so a local server can keep state between calls. The host provides `ScopedConnections` for the run, calls `RunConnections.begin` and then uses `connect_run` and `invoke_in_run`. The end of the scope closes the connections. Do not add a second `RunConnections` layer to the programs. The compiler repeats the turn code for each different layer, which made the `werk` program about 0.8 MB larger. Every call still checks the receipt, the grant and the listed descriptor. Calls to a local server take turns on its pipe. A failed call reports `MCP call failed.`, as in Werk, and the run keeps using that server. A call that times out is cancelled on the pipe and its late answer is ignored. A server that ends or breaks its pipe during a run is unavailable for the rest of it, and a changed definition ends its grants. Calls to a remote server share one session. A remote call that was already sent can still finish after another call fails, and the session closes only at the end of the run. A turn of a saved conversation does the same for its local servers only, through `connect_turn`, `invoke_in_turn`, `review_in_turn`, `write_in_turn` and `content_in_turn`, and starts a stopped one again when it's needed. That holds for a new message, a resumed one and background work. A server that exits after a reply starts again for the next call, before any tool call is sent. A server that grants only resources or prompts still starts for each read. The kept servers end when the turn ends, waits for an approval or changes the MCP settings. They share the turn's process group, so ending that group by force ends them too. The end of a turn, a changed setting and a failed call end a kept server as Werk does, and so does the end of a call that opened its own server: its input closes, the host waits up to 2 seconds for the exit and the end of the output, and a process that still runs gets SIGTERM, and after 2 more seconds SIGKILL. Servers that end together share these waits. Only the process that the host started gets a signal. The server behind a wrapper such as `npx` ends when its input closes, and one that ignores that can stay. Its remote sessions still open for each operation.

Create one `document_store(allow_local)` per account document and call `close_document_store(move store)` when it closes. The host supplies a read operation returning optional text and a write operation that returns after persistence. The store serializes edits through the write and reads committed state for every request. It accepts list, save, remove, disable and curated catalog requests. With local access off, the store hides and preserves desktop commands, refuses collisions and filters the catalog to URL servers. It never looks up an ambient variable or starts a transport.

With `account_document_call` the account host also supplies `AccountVariables.names`, `AccountVariables.n8n_instance_url` and `AccountVariables.forget`. The connector displays a safe n8n base in `n8nInstanceUrls` only for a visible instance template. It retires unused names under the document lock after a successful removal. Disabled servers, hidden local commands and unreadable definitions protect their references. The simpler `document_call` leaves cleanup to the host.

Removing a desktop server retires its unreferenced saved variables after the settings write succeeds. The n8n instance template also retires its unshared OAuth grant. Currently trusted checkout files also protect their references.

- **Ephemeral.** No manifest means no servers and no desktop reads. With a manifest, only that file is considered. It must be a regular UTF-8 JSON file up to 256 KiB, with unique keys, no extra fields, 1–32 servers and 1–128 tool grants per server. Each server requires a Boolean `required` and an integer `timeoutMs` from 100 through 60000. Use absolute executable paths. Environment and header values must reference `${WERK_MCP_NAME}` or the compatible `${LOOP_MCP_NAME}`. HTTP values can also start with `Bearer ` or `Basic `. Values must be single-line, trimmed and at least eight characters long.
- **Persistent.** The global file is `root/mcp.json`. Global entries win name collisions, followed by checkout order. Each project uses a read-only `.mcp.json`. Its approval in `trusted-mcp.json` binds its path and SHA-256 of the full file, including whitespace. Only trusted entries are expanded. Unknown settings fields survive global edits. Each file is limited to 1 MiB. A server may be stored without grants. Default startup timeout is 10 seconds and servers are optional unless marked required. Bare command names are resolved to binaries before spawning.
- **Templates.** Persistent URL, header and environment templates expand `${NAME}` once, preferring a saved keyring value over the ambient variable. Commands and arguments remain literal to keep credentials off process command lines. The settings view returns the configuration as written. Store references there and keep sensitive values in the keyring or environment. Only the saved, validated n8n instance value is shown for its standard URL template.
- **Policy.** Only `yolo` permits explicitly granted writes. Other policies omit them. Required writes under those policies, required tools on optional servers, or a required server with no usable grants fail preflight. Optional startup failures produce a scrubbed stderr warning. The host must restrict subagents to read access. A grant covers the entire tool, so verify the provider and its read/write classification before trusting it.
- **Transport.** A saved server keeps its address as written. It connects to any `http://` or `https://` address, with or without a query, and an address with userinfo is reported as invalid. Sign-in does not accept a remote `http://` address or a query yet. A run manifest needs HTTPS, or HTTP on `localhost`, `127.0.0.1` or `[::1]`, without userinfo, query or fragment. The client sends curl configuration over a private pipe to `/usr/bin/curl`. It disables curlrc, redirects, globbing, proxies and retries. It uses system TLS verification. Stdio uses newline-delimited JSON, and Streamable HTTP accepts JSON or SSE responses. One deadline covers startup and pagination, followed by a separate call deadline. Messages and the aggregate tool catalog are limited to 4 MiB.

### Persistent content permissions

`werkAccess` is a BloodyWerk extension to persistent server entries. Each list grants only its exact, case-sensitive members. A tool grant implies no content access. Omitting a list grants nothing. Each list accepts up to 128 distinct values. A standalone wildcard and variable expansion are rejected. Keep `--ephemeral` manifests tools-only.

This example configures a global server. It uses an illustrative host and a reference to a saved credential.

```json
{
  "mcpServers": {
    "issues": {
      "url": "https://issues.example.invalid/mcp",
      "headers": {"Authorization": "Bearer ${ISSUE_TOKEN}"},
      "werkAccess": {
        "resources": ["docs://guide"],
        "templates": ["docs://{id}"],
        "prompts": ["report"],
        "skills": ["triage", "skill://issues/audit/SKILL.md"],
        "events": ["issue.changed"]
      },
      "tools": {
        "open_questions": {"access": "read"},
        "answer": {"access": "write"}
      }
    }
  }
}
```

In a local saved conversation, use `werk_mcp` directly or through `call_tool` with namespace `werk`. The legacy `loop_mcp` and `loop` aliases also work. The host excludes ephemeral runs, subagents, review profiles, cloud and unattended turns from this application tool. Read-only runs receive inspection actions only. Saved denials and thread assignments are checked again at execution.

| Action | Additional fields | Behavior |
| --- | --- | --- |
| `list`, `status` | Optional `name` for list, required for status | Redacted connection state. Status can probe a trusted server with grants. |
| `search_catalog` | Optional `query` | Catalog suggestions without install arguments or icons. |
| `add`, `update` | `name` and transport fields. Add also accepts `from_catalog` with optional `name`. | Propose a transport change. Use variable references for headers and environment values. Add grants separately in settings. |
| `remove`, `enable`, `disable`, `sign_in` | `name` | Request explicit approval for the selected server. |
| `trust` | None | Review current project file paths and hashes. Review the actual file before trusting hidden transport details. |
| `list_resources`, `list_resource_templates` | `name` | Granted descriptors only, up to 20 pages. Templates grant metadata only. |
| `read_resource` | `name`, `uri` | Read the exact allowed URI. Ignore other URIs returned by the peer. Never fetch a linked URL or open a local path. |
| `list_prompts`, `get_prompt` | `name`, plus `prompt` and optional string-valued `arguments` for get | Check required and unknown arguments against the current listing. Return user or assistant content blocks as tool data. |
| `events`, `follows` | `name` for events, none for follows | Inspect granted push schemas or the current thread's subscriptions. |
| `follow`, `unfollow` | `name`, `event`, optional `arguments` and projection | Review a thread subscription or stop it by its exact server, event and arguments. |

For example, the model can request `{"action":"get_prompt","name":"issues","prompt":"report","arguments":{"topic":"triage"}}`. A direct `connectors.content` call supplies `"issues"` separately. Resource, prompt and skill operations support stdio and Streamable HTTP. Prompts, skills and events allow up to 50 listing pages. Repeated cursors, duplicate granted identities, mismatched attachments and unsupported response roles fail closed. A raw resource or template grant cannot target `skill:`.

Management proposals are human-reviewed even under `yolo`. The host reconstructs the request from the original call and compares the current source and proposal with the accepted card. An edited destination cannot inherit grants or credentials through this tool. Use the settings replacement flow to review such a change. A named lookup can offer repository trust, a missing-variable prompt for a global connection, or a new login for a static endpoint marked as needing authorization. Broad lists return immediately. Credential entry is a separate `mcp.setSecret` operation. Repair never writes the masked preview back to the configuration.

If the user signs in from a card before approval, run discovery with the current checkout and policy. Completing the original `sign_in` request then uses that verified connection, lists its available tools and leaves the receipt intact. When the card has yet to start sign-in, approval opens the browser and the host refreshes discovery after the callback.

After an approved change, pass the original card and the complete results from `management` and the refreshed `prepare` or `prepare_assigned` to `management_outcome(card, result, discovery)`. It can append the selected server’s verified tool names to a successful save, enable or sign-in reply. Other servers, descriptions and connection details stay out of that message. An unsuccessful refresh preserves the original reply.

### Remote skills

The host merges verified static manifests into `skills` and the model's skill list. Exact local names take precedence. Use `load_skill` with `{"name":"issues:triage"}`, then `{"name":"issues:triage","file":"refs/guide.md"}` for a declared file. Bare names must resolve uniquely. For an explicitly granted unlisted URI, use `{"name":"issues:skill://issues/audit/SKILL.md"}`. The client attempts `skills/get` only for an exact URI grant. Remote skills have no local preview or file-open operation.

The server must advertise resources and the skills extension. A SEP-2640 manifest must include the exact main URI. At most 512 files can appear under its folder, each at most 100 KiB. Decoded paths must be unique and cannot contain traversal or encoded separators. Every load checks the URI, byte count, SHA-256 digest and UTF-8. The main document needs top-level name and description fields. The review card shows the source and related paths without putting instructions in the transcript. Approval binds the account and the complete static version, including supporting files. The host keeps approved version IDs for the current turn only.

The private in-memory cache holds at most 200 entries and 4 MiB, respects the smallest advertised TTL, defaults to 60 seconds and caps at ten minutes. A zero TTL disables reuse. Every access rechecks the connection. Suspended turns serialize the cache as null.

### Push subscriptions and replies

Only explicitly granted global Streamable HTTP servers can deliver events. For the example above, the following `werk_mcp` request watches one issue and permits an approved read to check the current question.

```json
{
  "action": "follow",
  "name": "issues",
  "event": "issue.changed",
  "arguments": {"issue": 7},
  "subject": "Issue 7",
  "notices": [{
    "when": {"kind": "question"},
    "label": "Question",
    "category": "attention",
    "key": "questionId",
    "detail": "question",
    "snapshot": {"tool": "open_questions", "rows": "items", "where": {"issue": 7}},
    "response": {"tool": "answer", "text": "reply", "effect": "Sends an answer to the issue."}
  }]
}
```

- The first matching notice wins. Up to 24 rules can project flat scalar fields and safe HTTP or HTTPS links. Omitting `notices` accepts raw push data, clipped to 4,000 UTF-8 bytes, without catch-up. Use a projection to limit what reaches the transcript.
- Each snapshot needs an explicit read grant, `readOnlyHint: true` and no destructive hint. It reads structured content. Optional `page.next` and `page.before` describe pagination, with a 50-page bound and cycle checks. `onMissingDetail` can enrich a push only from a matching item. On a gap or reconnect the client refreshes approved snapshots.
- A response also needs a granted write under `yolo`, the same lookup key on the snapshot and a separate interactive approval for every reply. The server receives only the resolved item key and exact user-written text. Opaque `loop-follow:` references and literal IDs pass through the same gate. The client verifies that the item is still open and the prompt unchanged before sending. It never retries a write.
- The host passes a private ticket to `--host-worker`. It resumes interrupted subscriptions on thread open or a later eligible turn. While the app is open, a follow belongs to it: the worker delivers nothing after the app closed and ends within a second. It looks at `app-open.lock`, never at the lock that decides which copy of the app opens. If an app opens while the worker ends, the worker goes on. The next launch starts every saved follow that is not paused. A worker that the app started ends if the app is already closed. A worker that started without the app does not wait for it. A lease limits each generation to one worker. The worker checks the selected thread, account, permissions and definitions, observes heartbeats and retries transient failures with bounded backoff. Forbidden streams pause. A changed account or projection requires reviewing the subscription again. Unfollow before changing the approved definition.
- Journals in `root/mcp-follows/<thread digest>` checkpoint cursors and pending items atomically. Each thread permits 64 subscriptions. Each journal keeps at most 500 pending items, 500 recent event IDs and 200 delivered references. A full live inbox stops cursor advancement. The host appends keyed `mcp.update` events while the thread is idle and deduplicates a replay after a crash. Delivery starts no model turn. Removing the thread retires the journals.

## Authorization and lifecycle

Persistent secrets use macOS Keychain through `/usr/bin/security` or Linux Secret Service through `/usr/bin/secret-tool`. `mcp-credentials.json` stores names and opaque slot references. Credential values travel through private pipes. There is no plaintext fallback. An unavailable saved slot blocks substitution of a different ambient account. Replacing a client ID deletes its locally bound grants.

Interactive sign-in uses the host browser, a loopback redirect, a fresh random state and PKCE S256. The OS launcher receives only a local start URL. Generic authorization servers must support same-origin discovery and public dynamic registration or client ID metadata documents. Imported providers use pinned token endpoints and `http://127.0.0.1:33418/oauth/callback`. Dynamic registration uses an OS-selected port. The callback validates the host, state and any issuer parameter. When advertised, an issuer parameter is mandatory. Explicit authorization headers take precedence.

Credentials are bound to the normalized resource URL. The canonical `/mcp/v1` endpoints for Gmail, Drive, Calendar, Docs and Sheets share one Google Workspace consent. It requests offline access to `gmail.modify`, `gmail.settings.basic`, `drive`, `calendar.events` and `calendar.calendarlist.readonly`. The MCP tool grants still limit which operations a session can use.

Deployments may configure a token exchange broker by setting `N8N_WERK_OAUTH_BROKER_URL` and `BLOODYWERK_MCP_OAUTH_PUBLIC_CLIENTS`. The latter is a JSON object mapping provider names to their registered public client IDs. The legacy `N8N_LOOP_OAUTH_BROKER_URL` applies only when the Werk variable is absent. An empty value, `off` or `none` disables the broker. Use a trusted HTTPS base or a local loopback test server. Imported client registrations always use the provider directly.

Sign-in is synchronous and waits up to three minutes for a browser response. A concurrent list can observe `authorizing` and another request can cancel. The `mcp-signin-*.json` markers contain only a local port, opaque attempt ID and expiry, or a flag indicating that sign-in is needed. Settings and trust are checked again before saving tokens. An enabled, trusted and granted persistent server may renew an expired OAuth grant at preflight after revalidating its issuer, client and token endpoint. Ephemeral configuration cannot use these accounts. Sign-out removes the local grant first. For Google and broker-issued GitHub grants it also attempts remote revocation and reports any failure.

A new interactive attempt for the same account supersedes the earlier one. Cancellation interrupts pending discovery, registration, refresh and token exchange. A late loopback callback receives a 404 or a closed connection. The browser sees success only after the host saves the grant. The result page removes callback parameters from the visible URL.

Persistent reads can renew an expiring grant before dispatch. A rejected token can trigger a single renewal and replay only for a server-declared non-destructive read. Concurrent reads sharing a resource and credential store serialize renewal and reuse the newly issued token. The issuer, client, grant, configuration, assignment, policy, original discovery and tool definition must still match. Reviewed operations and writes require the original credential binding. A revoked refresh token clears the local grant. Temporary issuer failures preserve it.

Hosted deployments can use `external_callback(redirect)` for a separate in-memory receiver per account. Register a fresh unpredictable state with `start_external(callback, state, service, timeout_ms)`. Relay only the status and HTML from `receive_external(callback, query)` to the browser. An unknown, expired or consumed state returns JSON null. The host calls `wait_external(callback, state)` once and validates the returned issuer before exchanging a code. Keep this private result out of browser output, tool results and logs. Use `cancel_external(callback, state)` to withdraw a state and `close_external_callback(move callback)` after all waiters finish.

For concurrent desktop sign-ins on one numeric loopback port, create a receiver with `loopback_callback()` and run `serve_loopback_callback(receiver)` on one worker. Register and wait for each state through `receiver.callback` as above. A cancelled or consumed state gets HTTP 404 while other sign-ins continue. Call `stop_external_callback(receiver.callback)`, join the worker and remaining waiters, then release the listener with `close_loopback_callback(move receiver)`. This adapter delivers codes to the host. The host still validates the issuer, exchanges the code and saves the grant.

The host API carries no connection handle. Discovery records a random preflight ID and digests of the verified grants in `mcp-verified-*.json`. Invocation rechecks the approved files, policy, resolved transport and credentials, then reopens the server and verifies the selected tool definition. A changed definition or failed transport invalidates that ephemeral server's receipt. An application error is returned without replaying the call. The API supports independent tools that work in a fresh session. A workflow that requires several calls in one live session needs a host with a longer-lived connection handle. When several prepares share a state directory, checkout and manifest path, the latest one replaces the previous receipt.

An explicitly granted persistent HTTP read with `readOnlyHint` and no destructive hint may retry 408, 429, 502, 503 or 504 twice within its deadline. Backoff starts at 200 ms and then 400 ms. A 429 requires a valid `Retry-After`. Delays beyond one second stop recovery. Cancellable turn calls share three extra attempts per discovery receipt. A new turn must prepare a fresh receipt. The host must signal cancellation or retire the checkout when a new instruction interrupts the turn. Direct calls have independent retry limits. Reviewed operations, writes and ephemeral runs never take this path.

A saved server that rejects the initial Streamable HTTP method with 404, 405, 415 or 501 may announce a legacy SSE message endpoint. Only same-origin endpoints are accepted. The host never follows a redirect. A legacy stream closes with the current operation.

Scoped discovery filters exact names before credential resolution, OAuth renewal, process launch or HTTP discovery. It binds a sorted digest of each assigned name into the receipt. The scheduler must still enforce the bot's live per-tool permissions. A follow account binding survives OAuth token renewal. A new login, changed destination, new credential binding or altered server entry invalidates it.

Store the result of `tool_identity` with the original immutable approval. The binding covers the profile and checkout, preflight receipt, policy, account, grants, tool descriptor and canonical arguments. A new preflight invalidates the previous approval. Keep the binding private to the host. Never accept it from model arguments. A binding identifies an operation and confers no permission by itself. The host must check its live thread policy and consume the approval once. Use `invoke_in_thread` for conversations so an intervening follow still requires a current reply review.

For an explicit one-off write under `ask`, supply `AskWrite { thread, request_id, policy, server, tool, arguments, interactive, ephemeral }`. The host supplies the original thread and unique approval request ID and derives both flags and the policy from the live turn. Keep `interactive` false for unattended, background, bot and subagent calls. Preview requires the current unassigned persistent discovery, a trusted server and an explicit write grant. It verifies one live descriptor and the JSON arguments without invoking the tool. Repeating an unchanged preview before use reuses the same card. GitHub, follow replies and event approvals have separate checks and cannot use this path.

After explicit user approval, pass the original action and the same request to `invoke_ask_write` under the host turn lease. Consumption is serialized in the private discovery receipt before transport I/O. The receipt retains only request, identity and descriptor digests and a used flag. A failed or interrupted dispatch never retries. Each receipt can track up to 1,024 previews within the settings size limit. A new discovery retires all its cards. This mechanism never adds a write to `prepare`, `tool_identity` or ordinary `invoke` under `ask`.

`GoogleQuestions.ask(gate)` receives a one-use question with `needsUser` and `noRemember`. Show the original question and return its unchanged action with one `answers[0].choices` label selected by the user. Return JSON `null` for dismissal. Each accepted answer is sent with the original call and opaque request state after rechecking the binding. Duplicate labels, multiple fields, changed questions, missing selections and more than five rounds fail closed. Ordinary calls never advertise interactive forms.

`format_tool_result(result)` accepts the scrubbed inner MCP result. It renders text, resource links and attachment markers. `ToolResult.images` contains the decoded bytes and normalized media type of supported PNG, JPEG, GIF and WebP images only.

### Foreground MCP turns

When both catalog gateways are available, the host advertises `werk_mcp` in the `werk` namespace. Existing direct calls still work. Before starting a persistent foreground call, `normalize_thread_call` can resolve `mcp__server__tool` within the same trusted server and decode one JSON object supplied as a string. A literal configured name wins. All ordinary permission checks still apply to the resulting call.

The provider can pass a namespace, tool names or a name pattern to `find_tools`. Searches use the verified snapshot for the current turn. A scoped lookup shows the server's instructions on its first successful match. Missing names can suggest an available tool from that namespace. The host keeps server summaries and instructions separate from grants and discovery receipts.

The host can suspend a Google tool that requests a choice. Pass the same thread and call IDs to `invoke_granted_form` or `invoke_ask_form` and give each new question its own request ID. Keep the ticket private. On resume, `core.answer_tool_question` records the user's selection without finishing or authorizing the tool. The connector checks the original arguments, approval and connection again, then consumes the private continuation before sending a response. Call `discard_form` if the conversation abandons the question.

For a verified interactive read that lost authorization, `read_sign_in_review` checks the failed connection and produces a sign-in card. Keep the challenge with the outstanding call. After the user signs in and approves that card, `signed_in_read` checks the original thread, checkout, policy, request, arguments and tool definition against a fresh discovery. It returns an opaque binding for the normal dispatch path. Approval alone cannot refresh access. A second authorization failure ends that call.

Only successful reads with verified read metadata qualify for repeated-output references in the provider request. The original tool events retain the full output. A response body cannot mark itself as a read.

### Live tool catalogs

For a long-running host, call `open_tool_provider(root, cwd, policy, servers = .None)` once. Pass `.Some(names)` for a restricted assignment or `.Some([])` to clear it. Check the `catalog` envelope for discovery success and the initial descriptors and guides. Each handle in `sessions` starts with its verified listing, including the output validators, and keeps the original Streamable HTTP session. Use `session_server(session)` to identify it. Call `provider_namespaces(provider)` for the current namespace array before each turn and `close_tool_provider(move provider)` when the host is done. The receipt contains no transport session IDs or output schemas. A restarted worker needs a new discovery.

After persistent discovery, create `tool_session(root, cwd, policy, server, anchor)` with a verified native tool on that server as `anchor`. This uses `std.sys.Fs` and `std.sys.Random`. Keep the handle in memory. The first lookup opens a separate managed connection and checks the original discovery receipt. A new preflight, reassignment, credential change or lost anchor invalidates its access.

- `refresh_tools(session, force = false)` returns the current descriptors. A complete list lasts five minutes. A failed page leaves the last complete catalog and its output validators together. `session_state`, `tool_details` and `session_summary` inspect the local view.
- Call `session_namespace(session)` before constructing a new turn. The returned value is one namespace entry for `context.catalog`. It refreshes expired input schemas and omits ambiguous tools and names absent from the verified discovery receipt. After an authorization failure it can still show the last verified signatures for sign-in recovery while calls stay blocked. A new receipt, changed settings or a closed checkout invalidates the view.
- `find_session_tools(session, input)` searches exact names, literal patterns with optional start or end anchors, and keywords. A targeted namespace lookup refreshes first. The first successful lookup includes the server instructions.
- `tools_changed(session, message)` records a `notifications/tools/list_changed` notification from a host transport. SSE response streams and stdio also record these notifications. If a refresh is in progress it lists again before returning. Otherwise call `refresh_tools` to update the view immediately.
- `call_session_tool(session, tool, input)` requires an explicit read grant and non-destructive native read metadata. Only exact, known Linear and Notion operations on their official endpoints can omit the read hint. A lost Streamable HTTP session can reconnect once and retry a verified read. Concurrent callers share the replacement. A newly listed name still requires a preflighted grant to run.
- A retained HTTP read can retry transient responses twice under the same limits as a persistent read. Both discovery and the current listing must confirm a read, and the current listing must explicitly mark it read-only. Each attempt checks the receipt, connection and listing again. Reconnection and sign-in recovery do not start another round of retries.
- To retain one connection across turns, create `tool_read_turn()` once per turn. Pass it as the last argument of `call_session_tool`, `subagent_read` or `call_interactive_read` for all parallel reads that share that turn's cancellation signal. They share three extra attempts. Starting the next turn leaves the previous limit and the discovery receipt intact. Without this argument direct calls have independent limits, and interactive and subagent calls share a limit recorded on the discovery receipt.
- Use `subagent_read(session, tool, input)` for a restricted read that reports authorization expiry to its parent. A foreground host can instead call `call_interactive_read(session, scope, tool, input, project = "", worktree = "")`. Supply the live thread scope and resolved checkout IDs. The host's `ReadSignIn.confirm(scope, gate)` presents the exact `mcp.signIn` app action and observes cancellation while waiting. Return true only after the user signs in and a fresh `prepare` succeeds. A second reader in that thread can share the prompt or replace an interrupted leader. A single retry requires the same server configuration, an unassigned receipt and fresh read metadata. The approved handle follows that receipt only for the requesting scope through this API.
- For a regular bound operation outside a conversation, obtain `session_tool_identity(session, tool, input)` and supply its opaque binding as the fourth argument to `call_session_tool`. Existing policy checks still apply. Changed definitions require a new binding. Bound calls never retry. A structured output failure can refresh metadata without repeating the operation.
- Start a `read_history()` for each visible conversation window. `model_tool_text(mut history, call_id, result)` may refer to the first identical long read of that same tool, server and input. Keep `result.output` unchanged for events and reset history on resume.
- `stop_tool_session(session)` retires the handle and `close_tool_session(move session)` releases it. Operations use `ContentServices`. Streamable HTTP keeps its negotiated session until retirement. Stdio reopens its child and checks the current descriptor on each call. A legacy SSE peer announces a same-origin endpoint for each fresh stream. Its calls also recheck the descriptor before dispatch.

The client negotiates the 2025-11-25 initialize flow with support for 2025-06-18, 2025-03-26 and 2024-11-05 responses. It also handles 2026-07-28 `server/discover` when initialization is explicitly unsupported or receives HTTP 400. Push events negotiate the 2026 protocol directly. Streamable HTTP generates `Mcp-Method`, `Mcp-Name` and eligible `Mcp-Param-*` headers from the actual modern request and static SEP-2243 declarations. It terminates negotiated HTTP sessions with a bounded DELETE and closes child processes. Restart and sign-in report connection snapshots. Later lists report the latest persistent discovery for the checkout using the current configuration and credential index. Call `close_checkout(root, cwd)` to retire this checkout's receipt and return its servers to idle. This function returns a Boolean.

### Limits

- The host owns project/worktree resolution, CLI error and exit mapping, dedicated environment cleanup, session export redaction, model dispatch and subagent authorization. Keep state directories private. Keep trusted manifests, executable paths and credentials outside untrusted checkouts.
- The package scrubs exact resolved values from descriptors, result keys and values, and checks decoded MCP binary attachments. Arbitrarily transformed output, process inspection, external files, and downstream side effects require separate isolation.
- The event and snapshot argument validator implements a bounded local JSON Schema subset for objects, arrays, primitive types, unions, equality and bounds. Unsupported assertion keywords and external references fail closed. The advertised payload schema is metadata. A notice selects fields independently. A live stream uses the SEP-3415 push transport only. There is no separate SSE endpoint, polling or webhook fallback.
- Dynamic skills, full YAML interpretation, arbitrary edits to approval cards, server-initiated sampling, general elicitation and unsolicited browser authorization are outside this adapter. The optional Google single-choice callback needs a host UI. This package does not host a broker or metadata document service. Explicit `sign_in`, `trust` and `update` remain available when a targeted repair cannot be inferred safely.
- Keep credentials out of prompts, arguments and model output. Before an approval can suspend a batch, the host strips malformed MCP application arguments from queued calls and their private assistant message. It omits rejected arguments from the tool event as well. Arbitrary text supplied elsewhere can still enter transcripts.
- Verification used macOS, isolated loopback HTTP, a real Blood stdio child and the compiled CLI worker. OAuth fixtures substitute the OS credential store and browser launcher. They use no live accounts, public endpoints or external MCP packages. Real keyring access, vendor metadata, live HTTPS, Linux desktop integration and Windows execution remain unverified. The native keyring adapter supports macOS and Linux.

## Upstream mapping

| Werk sources | Blood implementation |
| --- | --- |
| `packages/protocol/src/mcp.ts`, `host-api/ipc.ts`, `mcp/src/service.ts` | `rpc.blood`, `install.blood` |
| `config.ts`, `config-store.ts`, `trust.ts`, `secrets.ts` | `store.blood`, `config.blood`, `environment.blood`, `keyring.blood` |
| `run-config.ts`, `run.ts`, `docs/cli-ci-contract.md` | `config.blood`, `provider.blood`, `json.blood` |
| `manager.ts`, `tool-client.ts` and MCP SDK wire operations | `protocol.blood`, `stdio.blood`, `http.blood` |
| `service.ts`, `manager.ts`, resources and prompts | `content.blood`, `pages.blood`, `content_tests.blood` |
| `mcp-app-tool.ts` and its tests | `app_input.blood`, `management*.blood`, `host/mcp_tools.blood`, `host/mcp_execute.blood` |
| `skills.ts`, `skills.test.ts`, `host/src/handlers/skill-handlers.ts` | `skill_manifest.blood`, `skills.blood`, `skills_tests.blood`, `host/mcp_skills.blood` |
| `events.ts`, `host/src/mcp-subscription.ts`, `threads/thread-follows.ts`, `threads/follow-updates.ts` and their tests | `event_schema.blood`, `number_identity.blood`, `follow_*.blood`, `host/mcp_worker.blood` and `host/mcp_*tests.blood` |
| `catalog.ts`, `icons.ts`, `google-icons.ts` | `catalog.blood`, `catalog_data.blood`, `catalog_source.blood`, `icons.blood`, `registry.blood` |
| `oauth.ts`, `clients.ts`, `test/oauth-server.ts` | `oauth.blood`, `oauth_browser.blood`, `signin.blood`, `clients.blood`, `oauth_tests.blood` |

## Verification from a clean checkout

Run `blood test packages/connectors/*.blood` and `blood test -k 'host.MCP'` at the workspace root with Blood 0.0.25. The regular host tests use the private worker entry inline. To verify the separate process, pass an absolute path to a freshly built CLI using `BLOODYWERK_TEST_BIN=/absolute/path/to/werk blood test -k 'host.MCP'`. The fixture launches `--host-worker` with a synthetic profile and a numeric loopback endpoint, then waits for it to exit.

The standalone [stdio smoke target](tests/stdio/main.blood) is a separate executable package. It launches its own compiled binary as the child, checks the exact environment, handles pagination and repeated startup notifications, and verifies resources, prompts, skill review and loading, a UTF-8 call and credential redaction. It also opens a live catalog, calls a verified read and rejects an ungranted tool.

The following commands run isolated checks, all connector and shared helper tests, and that standalone executable. Set `BLOOD` to the absolute compiler path if it is outside `PATH`.

```sh
set -eu
compiler="${BLOOD:-$(command -v blood)}"
work="$(mktemp -d)"
mkdir -p "$work/packages" "$work/apps"
cp -R packages/bw packages/connectors "$work/packages/"
cp -R packages/connectors/tests/stdio "$work/apps/stdio"
printf '%s\n' 'Workspace { members: ["packages/*", "apps/*"], toolchain: "0.0.25" }' > "$work/workspace.blood"
(
  cd "$work"
  "$compiler" check
  "$compiler" lint
  "$compiler" test
  "$compiler" build connectorstdio.main --dev -o "$work/stdio-smoke"
  "$work/stdio-smoke"
)
```

The smoke process exits with status zero on success. Test state lives in temporary directories and each test removes its own state. The build directory remains available for inspection at `$work`.

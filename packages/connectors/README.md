# MCP connectors

This package ports the host-facing parts of Werk's `packages/mcp` to Blood 0.0.25. Production code depends on the standard library and the workspace's `bw` package. It uses the system curl executable for TLS and HTTP. The connector never evaluates shell strings.

## Host API

`methods()` returns `["mcp","mcpCatalog","takePendingMcpInstall"]`. The entry points below return the shared JSON envelope `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}` and have no escaping failures.

| Entry point | Result |
| --- | --- |
| `call(name, args, root, cwd)` | The RPC result. Pass `args` as a JSON array string. |
| `prepare(root, cwd, config_path, ephemeral, policy)` | An array of verified descriptors with `namespace`, `tool`, `description`, `inputSchema` and `access`. |
| `invoke(root, cwd, config_path, ephemeral, policy, server, tool, input)` | The successful MCP call result, including its content blocks. Pass `input` as a JSON object string. |
| `queue_install(root, link)` | A validated desktop install proposal. This internal adapter has no RPC channel. |

All arguments are strings except the Boolean `ephemeral`. Supply absolute paths for the private application state directory `root` and active checkout `cwd`. The host resolves project and worktree IDs, checks caller permissions, filters subagent writes, and supplies the same policy it used for discovery. For an ephemeral turn, give that run its own private state directory. Resolve a CLI manifest relative to the invoking directory before changing directories. A relative path passed directly to the adapter resolves under `cwd`.

The host supplies `std.sys.Fs`, `std.sys.Env`, `std.sys.Clock` and `std.sys.Process`. The RPC wrapper also needs `std.sys.Net` and `std.sys.Random`. Discovery needs `std.sys.Random`, `std.os.Libc` and `std.tasks.Tasks`. Use `std.tasks.Tasks = std.tasks.PoolTasks` for concurrent startup. The manifest opts into FFI for the standard library's stderr diagnostic. A dependent executable must allow this dependency with `allow_ffi: true`. The desktop queue needs only `std.sys.Fs`.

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

`takePendingMcpInstall` takes `[]` and claims the latest queued `{"name":"…","url":"…"}` once, returning `null` when empty. The queue accepts `werk://mcp/install` and legacy `loop://mcp/install` links with a URL parameter and optional name. Queuing never installs or connects to a server.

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

A stdio server replaces `url` and `headers` with `command`, optional literal `args` and optional `env`. For example, use `"command":"/opt/bin/issues-mcp","args":["--stdio"],"env":{"TOKEN":"${WERK_MCP_ISSUES}"}`. The process receives just the configured environment. Its working directory is the directory containing its config file.

- **Ephemeral.** No manifest means no servers and no desktop reads. With a manifest, only that file is considered. It must be a regular UTF-8 JSON file up to 256 KiB, with unique keys, no extra fields, 1–32 servers and 1–128 tool grants per server. Each server requires a Boolean `required` and an integer `timeoutMs` from 100 through 60000. Use absolute executable paths. Environment and header values must reference `${WERK_MCP_NAME}` or the compatible `${LOOP_MCP_NAME}`. HTTP values can also start with `Bearer ` or `Basic `. Values must be single-line, trimmed and at least eight characters long.
- **Persistent.** The global file is `root/mcp.json`. Global entries win name collisions, followed by checkout order. Each project uses a read-only `.mcp.json`. Its approval in `trusted-mcp.json` binds its path and SHA-256 of the full file, including whitespace. Only trusted entries are expanded. Unknown settings fields survive global edits. Each file is limited to 1 MiB. A server may be stored without grants. Default startup timeout is 10 seconds and servers are optional unless marked required. Bare command names are resolved to binaries before spawning.
- **Templates.** Persistent URL, header and environment templates expand `${NAME}` once, preferring a saved keyring value over the ambient variable. Commands and arguments remain literal to keep credentials off process command lines. The settings view returns the configuration as written. Store references there and keep sensitive values in the keyring or environment. Only the saved, validated n8n instance value is shown for its standard URL template.
- **Policy.** Only `yolo` permits explicitly granted writes. Other policies omit them. Required writes under those policies, required tools on optional servers, or a required server with no usable grants fail preflight. Optional startup failures produce a scrubbed stderr warning. The host must restrict subagents to read access. A grant covers the entire tool, so verify the provider and its read/write classification before trusting it.
- **Transport.** Use HTTPS or HTTP on `localhost`, `127.0.0.1` or `[::1]`, without userinfo, query or fragment. The client sends curl configuration over a private pipe to `/usr/bin/curl`. It disables curlrc, redirects, globbing, proxies and retries. It uses system TLS verification. Stdio uses newline-delimited JSON, and Streamable HTTP accepts JSON or SSE responses. One deadline covers startup and pagination, followed by a separate call deadline. Messages and the aggregate tool catalog are limited to 4 MiB.

## Authorization and lifecycle

Persistent secrets use macOS Keychain through `/usr/bin/security` or Linux Secret Service through `/usr/bin/secret-tool`. `mcp-credentials.json` stores names and opaque slot references. Credential values travel through private pipes. There is no plaintext fallback. An unavailable saved slot blocks substitution of a different ambient account. Replacing a client ID deletes its locally bound grants.

Interactive sign-in uses the host browser, a loopback redirect, a fresh random state and PKCE S256. The OS launcher receives only a local start URL. Generic authorization servers must support same-origin discovery and public dynamic registration. Imported providers use pinned token endpoints and `http://127.0.0.1:33418/oauth/callback`. Dynamic registration uses an OS-selected port. The callback validates the host, state and any issuer parameter. When advertised, an issuer parameter is mandatory. Credentials are bound to the exact normalized resource URL. Explicit authorization headers take precedence.

Sign-in is synchronous and waits up to three minutes for a browser response. A concurrent list can observe `authorizing` and another request can cancel. The `mcp-signin-*.json` markers contain only a local port, opaque attempt ID and expiry, or a flag indicating that sign-in is needed. Settings and trust are checked again before saving tokens. An enabled, trusted and granted persistent server may renew an expired OAuth grant at preflight after revalidating its issuer, client and token endpoint. Ephemeral configuration cannot use these accounts. Sign-out clears local credentials and does not revoke the account remotely.

The host API carries no connection handle. Discovery records a random preflight ID and digests of the verified grants in `mcp-verified-*.json`. Invocation rechecks the approved files, policy, resolved transport and credentials, then reopens the server, verifies the selected tool definition and makes one call. A changed definition or failed transport invalidates that ephemeral server's receipt. An application error is returned without replaying the call. The API supports independent tools that work in a fresh session. A workflow that requires several calls in one live session needs a host with a longer-lived connection handle. When several prepares share a state directory, checkout and manifest path, the latest one replaces the previous receipt.

The client negotiates the 2025-11-25 initialize flow with support for 2025-06-18, 2025-03-26 and 2024-11-05 responses. It also handles 2026-07-28 `server/discover` when initialization is explicitly unsupported or receives HTTP 400. It terminates negotiated HTTP sessions with a bounded DELETE and closes child processes. A restart or sign-in reports a connection snapshot. A later list shows idle once the probe has closed.

### Limits

- The host owns project/worktree resolution, CLI error and exit mapping, dedicated environment cleanup, session export redaction, model dispatch and subagent authorization. Keep state directories private. Keep trusted manifests, executable paths and credentials outside untrusted checkouts.
- The package scrubs exact resolved values from descriptors, result keys and values, and checks decoded MCP binary attachments. Arbitrarily transformed output, process inspection, external files, and downstream side effects require separate isolation.
- This interface covers MCP tool discovery and calls. It does not implement remote skills, prompts, follow subscriptions, legacy separate SSE endpoints, unsolicited browser authorization, server-initiated sampling or interactive tool elicitation. Unsupported requests fail closed. No external OAuth broker, client metadata document service or provider-specific approval UI is included.
- The implementation targets macOS and Linux. Verification here used macOS, isolated loopback HTTP and a real Blood stdio child. Tests substitute only the OS credential store and browser launcher during OAuth. They use no live accounts, public endpoints or external MCP packages. Vendor metadata, real keyring access, live HTTPS and Linux desktop integration remain unverified.

## Upstream mapping

| Werk sources | Blood implementation |
| --- | --- |
| `packages/protocol/src/mcp.ts`, `host-api/ipc.ts`, `mcp/src/service.ts` | `rpc.blood`, `install.blood` |
| `config.ts`, `config-store.ts`, `trust.ts`, `secrets.ts` | `store.blood`, `config.blood`, `environment.blood`, `keyring.blood` |
| `run-config.ts`, `run.ts`, `docs/cli-ci-contract.md` | `config.blood`, `provider.blood`, `json.blood` |
| `manager.ts`, `tool-client.ts` and MCP SDK wire operations | `protocol.blood`, `stdio.blood`, `http.blood` |
| `catalog.ts`, `icons.ts`, `google-icons.ts` | `catalog.blood`, `catalog_data.blood`, `registry.blood` |
| `oauth.ts`, `clients.ts`, `test/oauth-server.ts` | `oauth.blood`, `oauth_browser.blood`, `signin.blood`, `clients.blood`, `oauth_tests.blood` |

## Verification from a clean checkout

Run `blood test -k 'MCP'` at the workspace root with Blood 0.0.25. The normal tests need no prebuilt fixture or extra harness. The standalone [stdio smoke target](tests/stdio/main.blood) is a separate executable package. It launches its own compiled binary as the child, checks the exact environment, handles pagination and notifications, and verifies a UTF-8 call and credential redaction.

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

# BloodyWerk web

`web.main` serves a workspace UI for **one operator on a trusted computer**. Open the printed `http://127.0.0.1:<port>` address in a local browser. The UI is server-rendered in Blood using semantic HTML, CSS, native forms and ordinary links. It needs no JavaScript, Node, package bundler, CDN or static asset directory.

The browser contacts the local web app. The web app talks to a fixed [BloodyWerk API server](../server/API.md) with an operator-provided bearer. The browser sees an independent local session cookie and form token. This is a separate process from `server.main`. Leave the API server’s `WEB_DIR` unset for this setup.

## Build and test

Run these commands from the workspace root with Blood 0.0.25 and `/usr/bin/curl` installed. Workspace package `bw` supplies JSON helpers. The `md` and `html` packages ship with Blood.

```sh
blood check apps/web
blood lint apps/web
BLOOD_NO_VERDICT_CACHE=1 blood test apps/web --engine native
mkdir -p apps/web/dist
blood build web.main -o ./apps/web/dist/web
```

To test both packaged executables together, also build the API server. Use absolute paths to trusted local binaries.

```sh
mkdir -p apps/server/dist
blood build server.main -o ./apps/server/dist/server
BLOOD_NO_VERDICT_CACHE=1 \
BLOODYWERK_SERVER_TEST_BIN="$PWD/apps/server/dist/server" \
BLOODYWERK_WEB_TEST_BIN="$PWD/apps/web/dist/web" \
blood test apps/web/packaged_tests.blood --engine native
```

The regular tests cover HTTP framing and form validation, session rotation and expiry, escaped views, Markdown, event parsing, an idle preconnect, large-workspace archive retrieval, expired API access and cancellation after a streamed delta. The optional executable test runs when `BLOODYWERK_WEB_TEST_BIN` is set. It requires `BLOODYWERK_SERVER_TEST_BIN` too. It launches both programs with a temporary home and fresh keys, creates an isolated project and thread, changes preferences, sends a question, checks saved history, cancels a second turn, archives and restores the thread, signs out and checks clean SIGTERM exits. Its model endpoint is an ephemeral loopback fixture. The tests exercise actual HTTP requests and generated markup. They do not launch a graphical browser, connect to a live model or inspect personal credentials.

## Run

Start the [API server](../server/README.md) first. Supply an already-authorized bearer for its workspace. In pairing mode prefer a dedicated device bearer. An operator bearer also works for a local pairing setup. Account modes require the issued account session. The web app does not perform OAuth, pair devices, store login tokens in browser storage or manage the server’s keys.

Use a separate, random local **web access key**. Keep both secret files outside repositories, server data and all served or shared folders. The following example uses the operator file from the API server’s local setup. It creates the browser key once without printing it.

```sh
umask 077
service_dir="$HOME/.bloodywerk-service"
mkdir -p "$service_dir"
export BLOODYWERK_WEB_TOKEN_FILE="$service_dir/operator.token"
export BLOODYWERK_WEB_ACCESS_KEY_FILE="$service_dir/browser.key"
if ! test -e "$BLOODYWERK_WEB_ACCESS_KEY_FILE"; then
    (set -C; openssl rand -hex 32 > "$BLOODYWERK_WEB_ACCESS_KEY_FILE") || exit 1
fi
apps/web/dist/web
```

Enter the contents of `browser.key` in the local sign-in form using a trusted method. Never enter the API bearer in the browser or put secrets in links. A password manager can supply the web key. Use the exact numeric host and port printed on startup. Close the app with SIGINT or SIGTERM and restart it whenever changing configuration.

| Environment variable | Meaning |
| --- | --- |
| `BLOODYWERK_WEB_ENDPOINT` | API origin. Defaults to `http://127.0.0.1:4317`. HTTPS origins with system-trusted certificates are accepted. HTTP is limited to `127.0.0.1`, `localhost` or `[::1]`. No user information, base path, query or fragment. |
| `BLOODYWERK_WEB_PORT` | Local IPv4 loopback port, default `4318`. Use `0` for an OS-assigned port or `1024` through `65535` for a fixed port. |
| `BLOODYWERK_WEB_TOKEN_FILE` or `BLOODYWERK_WEB_TOKEN` | Required API bearer. This authorizes the outgoing API calls. |
| `BLOODYWERK_WEB_ACCESS_KEY_FILE` or `BLOODYWERK_WEB_ACCESS_KEY` | Required local sign-in key. It must differ from the bearer. |

Each secret accepts exactly one source. Use random 32–512 character bearer strings. Private regular files of at most 1 KiB, mode 0400 or 0600 with one link, are preferred. The file reader refuses symlinks. Direct environment values may be readable by other processes with sufficient privileges. The web app reads configuration at startup and keeps the upstream bearer in memory. Its HTTP adapter passes a fixed curl configuration over stdin. The child receives a minimal environment, verified TLS, no curl startup file, no proxies and no redirect following.

## Working in the browser

- Navigate projects, pinned and recent threads, search results and archived conversations. Thread history is read in pages of 200 events. Reading a thread leaves the desktop’s selection unchanged. Project pages retain cursors to reach older archived threads outside the recent workspace feed.
- Add a project from an HTTPS repository address, or a relative subfolder if the server has a dedicated `FOLDERS` root. The server controls directory creation. Create a thread, rename it, pin it, mark it read or unread, archive it or restore it.
- Use Settings for session-local light, dark or system color schemes and spacing. Workspace preferences cover prompt suggestions, handling messages during desktop turns and the default place for desktop threads.
- Text turns require the API server’s `serverTurns:true` capability. The host chooses the model. The sender provides only text and optional project or thread IDs. Previous conversation text may be sent to a real model by the configured server and may incur charges. This client offers no file, attachment or tool grants.
- The separate live page updates every two seconds. Pause updates and use **Refresh once** to read at your own pace. **Stop** requests cancellation. Automatic refresh never targets an editable composer. With an unavailable event stream the client waits for the final turn response. Navigate back to saved history after an interruption before resubmitting.
- Markdown supports tables, task lists, code fences, lists, blockquotes and simple formatting. Raw HTML stays inert. Images become alt text. Only explicit HTTPS links with a qualifying DNS hostname and no credentials, ports, query strings or fragments become clickable. Review external destinations before following links. Tool rows show names and status. Raw input, output, debug payloads and private reasoning are omitted.

## Boundaries

The listener is fixed to `127.0.0.1`. Do not expose it through a public reverse proxy, port forwarding or a shared-host deployment. The browser connection is plain HTTP loopback. Cookies are host-scoped across ports, so local processes and other services on this host must be trusted. One sign-in rotates the prior session. The HttpOnly, SameSite=Strict cookie expires after eight hours, with a server-side idle limit of 30 minutes. Eight failed sign-ins within a minute trigger a temporary block. The app checks Host and Origin, verifies per-session form tokens and uses a restrictive content security policy and no-store responses.

Sign out ends the local session. It does not revoke the provisioned API bearer or request a turn cancellation. Stop a turn first if necessary. An API 401 clears the local session. Use a dedicated server bearer per client since the cancellation endpoint scopes requests to the submitting bearer.

The single event loop accepts 16 local connections, one request each. Short API calls run serially with a ten-second timeout per call. A separate pair of nonblocking child pipes handles turn results and server-sent events. Only one turn runs at once. Limits include 16 KiB request headers, 128 KiB form bodies, 32 KiB UTF-8 prompts, 16 MiB API responses, 100 KiB per message preview and 4 MiB rendered pages. Event previews are bounded and may stop early on large streams. This UI does not provide desktop-level tabs, checkout management, a terminal, file editing, embedded interactive artifacts, model administration or background notifications.

## Upstream mapping

Werk’s `apps/desktop/src/renderer/src/web.tsx`, `lib/remote-host.ts`, `lib/web-session.ts` and shared `app/` renderer inform this client. The port uses a local Blood HTTP process for session state and form actions. The API wire contract follows `packages/protocol/src/host-api/ipc.ts` and the [Blood server](../server/API.md), with `X-N8N-Loop-API: 2` and bearer authorization.

| Operation | Wire request |
| --- | --- |
| Capabilities and events | `GET /api/capabilities` and `GET /api/events` |
| Workspace and settings | `POST /api/call` with `{name,args}` for `getWorkspace`, `getSettings`, `updateSettings` |
| Thread reads | `listProjectThreads [projectId,{offset,limit}]`, `searchThreads [query,{limit}]`, `getEarlierThreadEvents [threadId,beforeSeq,200]` |
| Edits | `createProject [input]`, `newThread [projectId]`, `renameThread [id,title]`, `pinThread [id,bool]`, `archiveThreads [[id],bool]` and `markThreadsRead [[id],bool]` |
| Turns | `POST /api/turn` with `{prompt,threadId?,projectId?}` and `POST /api/turn/cancel` with `{}` |

There is no general-purpose RPC forwarder. Add a route, validate its fields, define the exact request tuple, render only the necessary result fields and cover it with a loopback test before expanding the allowlist.

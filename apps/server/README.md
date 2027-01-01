# Bloodywerk server

`server.main` is the Blood port of Werk’s single-process HTTP server. It listens on `127.0.0.1:4317` by default. A registry owns paired devices or signed-in accounts. Calls reach the shared Blood host. Each account has independent sync data. The default storage is local. Account deployments can use PostgreSQL, Google Cloud Storage (GCS), or both.

A request authenticates with an `Authorization: Bearer …` header or, in a browser, with the HttpOnly `rokura_session` cookie that pairing or sign-in sets. As in Werk, these routes answer without either: health, `GET /api/capabilities`, pairing redemption, sign-in, the MCP OAuth routes, web files and the canvas kit. A request that changes something with only the cookie must send JSON, the version header or a same-origin fetch mark. No default token is built in. Query parameters and forwarded identity headers do not authenticate requests. See [Browser sessions](#browser-sessions).

See [API.md](API.md) for HTTP examples, sync formats, storage operations and compatibility limits.

## Build and verify

Use Blood 0.0.25 from the workspace root. The build uses the workspace members `apps/server`, `packages/bw`, `packages/cloudproject`, `packages/cloudstore`, `packages/files`, `packages/protocol`, `packages/tasks`, `packages/workspace`, `packages/host` and the host’s transitive workspace dependencies.

```sh
blood check apps/server
blood lint apps/server
BLOOD_NO_VERDICT_CACHE=1 blood test apps/server --engine native
mkdir -p apps/server/dist
blood build server.main -o ./apps/server/dist/server
apps/server/scripts/smoke-headless.sh "$PWD/apps/server/dist/server"
```

The smoke script accepts `BLOOD=/path/to/blood`. By default it prefers the repository’s local toolchain if present. It runs a Blood client against the specified executable, using a temporary home, a random test bearer and an OS-assigned IPv4 loopback port. It tests public readiness, bearer auth, local PKCE login, authenticated host and sync calls, revocation, the exclusive state lock and SIGTERM shutdown. A loopback Chat Completions fixture checks a new conversation, resume, SSE, account isolation and cancellation. A loopback GCS fixture verifies that a second run of the packaged binary can restore a session, workspace, private scratchpad and binary object with an empty local cache. It resumes the same conversation and confirms that both answers persist in the restored thread. The native test suite also exercises conflicting writes, storage loss and an isolated OAuth transport. No live credentials or provider access are needed. The tests require `/usr/bin/curl` with support for `%header{}` in `--write-out`.

The native test in `scale_transfer_tests.blood` sends 1,000 histories in compressed batches through the account HTTP parser, retries the batches, then verifies every page and a 1.5 MB binary. It uses an in-memory filesystem. The separate `postgres_fixture_tests.blood` gate requires a marked disposable TLS database or the local embedded test binaries. It checks sign-in, revocation, snapshots, conflicting writes and an indexed manifest of 3,000 histories and 1,200 blobs beside a second account. The gate also runs the native remote client against the real account listener, with two disposable profiles for one account and a third profile for another. It verifies conditional log offsets and journal recovery, cross-device scratchpad edits and absence of local pad data. The scale fixture reuses content digests and counts object reads to verify that manifest requests need only the index. Run these files with `blood --frozen test apps/server/scale_transfer_tests.blood apps/server/postgres_fixture_tests.blood --engine native --timeout 180` in the isolated test environment. No hosted account, object bucket or identity provider is needed.

The package declares `ffi: Ffi {}` and grants its `host` and `files` dependencies `allow_ffi: true`. The server adds no global workspace grants. Keep the root `package.lock` available for dependencies of the host such as the `files` package’s Blood `regex` dependency. The executable provides `std.sys.Host`, `std.os.Libc`, pooled tasks and then `std.sys.Env.Snapshot` for workers. The listener needs networking, polling, clock, randomness, filesystem access, signal handling and standard I/O. Preview reads use the standard library’s descriptor-relative filesystem APIs. The host also needs DNS, subprocesses, environment and tasks. The cloud adapter uses the standard library’s filesystem and subprocess services. Run as a dedicated unprivileged OS user, with a minimal service environment and a private home.

## Start on loopback

Use a new private service directory and a high-entropy bearer. The example creates the token and the key for saved secrets once and avoids printing them or passing them on a command line. Run the server in the foreground.

```sh
umask 077
service_dir="$HOME/.bloodywerk-service"
mkdir -p "$service_dir"
export BLOODYWERK_TOKEN_FILE="$service_dir/operator.token"
export BLOODYWERK_DATA_DIR="$service_dir/state"
if ! test -e "$BLOODYWERK_TOKEN_FILE"; then
    (set -C; openssl rand -hex 32 > "$BLOODYWERK_TOKEN_FILE") || exit 1
fi
if ! test -e "$service_dir/secret.key"; then
    (set -C; openssl rand -base64 32 > "$service_dir/secret.key") || exit 1
fi
export N8N_WERK_SECRET_KEY="$(cat "$service_dir/secret.key")"
apps/server/dist/server
```

From a second shell, set `BLOODYWERK_TOKEN_FILE` to the same path. For account modes use a session bearer file in the second command after sign-in.

```sh
/usr/bin/curl --disable --noproxy '*' --fail --silent --show-error http://127.0.0.1:4317/healthz
{ printf 'Authorization: Bearer '; cat "$BLOODYWERK_TOKEN_FILE"; printf '\n'; } |
    /usr/bin/curl --disable --noproxy '*' --fail --silent --show-error --header @- \
    --header 'Content-Type: application/json' --header 'X-N8N-Loop-API: 2' \
    --data '{"name":"getWorkspace","args":[]}' http://127.0.0.1:4317/api/call
```

Send SIGINT or SIGTERM to stop. Only one instance may use a data directory. Restart after changing configuration. Rotating the operator bearer does not invalidate existing devices or account sessions. Revoke those separately through the API. Back up the entire data directory with the process stopped. Protect backups, working trees and provider credentials separately.

## Configuration

The table gives suffixes for `BLOODYWERK_`. Empty values fall through to `N8N_WERK_`, `N8N_LOOP_` and `ROKURA_` in that order. Variables are read at startup. The executable does not load a dotenv file.

| Suffix | Meaning |
| --- | --- |
| `TOKEN_FILE` or `TOKEN` | Optional operator bearer. Without it, a server in pairing mode prints one pairing code at startup. Prefer a bearer file. It must be a single-link regular file of at most 1 KiB with mode 0400 or 0600. Token length is 32–512 ASCII bearer characters. `SERVER_TOKEN` is a fallback for `TOKEN`. Use only one source. |
| `HOST` | `127.0.0.1` by default. `localhost` and `::1` also select loopback. See the proxy restrictions below for `0.0.0.0`. |
| `PORT` | Defaults to the unprefixed `PORT`, then 4317. Zero requests an ephemeral port printed at startup. |
| `DATA_DIR` | Defaults to the first existing `~/.n8n-werk-server`, `~/.n8n-loop-server` or `~/.rokura-server`, otherwise the first path. Use a new explicit directory for this build. |
| `SIGN_IN` | `pairing` by default. `local` is an unverified email flow for isolated HTTP loopback tests. `google` enables account sign-in. |
| `PUBLIC_URL` | Canonical origin, default `http://localhost:<port>`. Use an HTTPS origin for a proxy. No user info, base path, query or fragment. |
| `ALLOWED_EMAILS` and `ALLOWED_DOMAINS` | Comma-separated, case-insensitive. A match in either list allows the address. Empty lists allow every address accepted by the configured sign-in provider. |
| `SECRET_KEY` | Required key for saved secrets: the base64 of 32 random bytes. Here the prefix `BLOODYWERK_` comes after the three prefixes of Werk, and `WERK_SECRET_KEY` is the last fallback. With another key, saved secrets can no longer be opened. As in Werk, the Compose file reads only the `N8N_WERK_` and `N8N_LOOP_` names, and else uses a public key that is for local use only. |
| `LOGIN_TOKEN_FILE` or `LOGIN_TOKEN` | Optional, independent Google sign-in bearer restricted to `/auth/`. It must differ from the operator token. The same file permissions apply. |
| `FOLDERS` | Existing directory shared with all paired devices. Pairing mode only. Without it the server creates an isolated working directory and rejects machine-local project sources. |
| `WEB_DIR` | Optional existing directory containing trusted web files and any `kit/` resources. Everyone who can reach the server can read it. Without it the canvas kit comes from `DATA_DIR/kit/`, and then from the kit that the package contains. |
| `EXTRA_METHODS` | Comma-separated upstream remote invoke names. Only the operator in pairing mode can use this extension. Leave empty unless the host methods and their side effects have been reviewed. |
| `ENABLE_TURNS` and `TURN_MODEL` | Turns are off by default. Set `ENABLE_TURNS=1` and a trusted `provider/model` to enable the authenticated text-only endpoint. |
| `DATABASE_URL_FILE` or `DATABASE_URL` | PostgreSQL connection URL for account storage. Prefer a private file. See the storage requirements below. |
| `DB_CA_FILE` | Optional absolute path to a trusted PostgreSQL CA bundle. |
| `GCS_BUCKET` | Dedicated Google Cloud Storage bucket for account objects. With no database configured, the bucket also stores the registry and account indexes. |
| `GCS_ACCESS_TOKEN_FILE` or `GCS_ACCESS_TOKEN` | Required with a bucket. Prefer a private rotating OAuth access-token file. |
| `BIND_BEHIND_TLS_PROXY` | `1` explicitly acknowledges a private reverse-proxy network when binding `0.0.0.0`. An HTTPS `PUBLIC_URL` is also required. |

Keep `WEB_DIR`, `FOLDERS` and `DATA_DIR` separate. The server rejects overlap and bearer files under web content, workspace folders or `DATA_DIR/server`. Keep secret files outside all three trees, readable only by the service account. Use a fresh service home with no personal CLI credentials or project configuration. The service cannot isolate untrusted tenants from the privileges of its OS user.

`/oauth/mcp/*` counts its limit of 30 requests a minute by the last entry of `X-Forwarded-For`, as Werk does. When the header is absent or its last entry is empty, the direct address counts. A proxy must append its entry to the same header line or replace the header, because the server refuses a repeated header. A proxy that passes the header on unchanged, or a caller that reaches the listener directly, can name any address and get past the limit. Each exchange holds up the other requests until the provider answers, so such a caller can slow the whole server.

One optional setting requires the exact name below and defaults to off.

- `BLOODYWERK_TRUST_PROXY_CLIENT_IP=1` gives each client a separate rolling rate limit for Google sign-in. Only enable it behind the explicitly configured private TLS proxy when the proxy appends the direct client's numeric address to `X-Forwarded-For` on every request and no client can reach the listener directly. The server considers only the final address. Missing or malformed entries share one limit. The server keeps short-lived address hashes in memory and never accepts a forwarded identity.

## Authentication and TLS

**Pairing** gives authorized devices the same owner workspace and privileges on files under `FOLDERS`. An operator or a paired device requests a six-digit code, and any device that can reach the server redeems it once within 10 minutes. A server without an operator prints its first code in its log, so protect that log. The code is the whole proof: anyone who has it gets a device token. After 1,000 wrong codes in 10 minutes, pairing answers 429 until the window ends. Only share a folder dedicated to this service. Creating a project can create missing subdirectories beneath it. A change to the canonical shared folder selects a separate owner profile. Headless file deletion is permanent.

**Account modes** separate host profiles, work directories and sync stores. Anyone who can reach the server can read the capabilities and start a sign-in. Workspace and storage access then require the issued account session. Local sign-in never proves email ownership. Use a separate throwaway data directory for it, never a production service.

**Google** requires a fixed port, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` and a registered redirect URI of `<PUBLIC_URL>/auth/google/callback`. Unprefixed Google variables take precedence over their prefixed forms. Specify an email or domain allowlist for a private service. The login uses S256 PKCE, state and a nonce. The server accepts the ID token only from Google’s fixed token endpoint over verified system TLS. It checks the algorithm field, issuer, audience, authorized party if present, expiry, nonce, subject and verified email. It relies on the authenticated direct token exchange for authenticity and performs no independent offline JWT signature check. Do not accept ID tokens from clients.

The listener speaks HTTP. Keep it on loopback behind a trusted HTTPS reverse proxy, or restrict an explicitly enabled wildcard bind to a private proxy network with a firewall. The proxy flag cannot verify the network or provide encryption. Send `X-Forwarded-Proto: https`, or cookies lack `Secure` and the links in saved pages use HTTP. Preserve bearer headers, cookies and `Host`, because saved pages link to that name. The server also reads `X-Forwarded-Host`. It uses the forwarded name only to choose between its fixed public addresses, never to identify a caller. Also turn off event-stream buffering, set stream timeouts above 25 seconds and limit request rates. Exclude secrets, query strings, request bodies and login redirects from logs. Never forward a bearer across origins.

A Google sign-in needs no bearer by default, and the allowlists decide who gets an account. One address gets 30 exchanges with Google a minute. The server cannot tell callers apart behind a proxy on the same machine, so there the proxy must limit `GET /auth/google/callback` for each address. Behind a proxy on another machine, set `BLOODYWERK_TRUST_PROXY_CLIENT_IP=1`, or all callers share one limit. An account keeps its newest 512 sessions. An exchange holds up other requests until the provider answers. To keep strangers from starting one, supply a separate `LOGIN_TOKEN_FILE` and use a trusted HTTPS proxy that authenticates access, strips supplied credentials on the login routes and injects only this login bearer on `GET /auth/start`, `GET /auth/google/callback` and `POST /auth/token`. The proxy must cover both the browser and the desktop token exchange. Never inject the operator bearer. Forward each client’s own session on the other routes.

### Browser sessions

Pairing, `POST /auth/token` and `GET /api/me` set `rokura_session`, and `/api/call` and `/api/events` set it again when it differs from the bearer. It has `HttpOnly`, `SameSite=Lax`, a 400-day lifetime and, when the proxy sends `X-Forwarded-Proto: https`, `Secure`. Sign-out revokes the token and clears the cookie. A saved page runs in a sandbox with an opaque origin and gets no cookie, so a frame is redirected to `/_preview/~<ticket>/…`. A ticket stands for one session on one preview for 12 hours. It never contains the token, and it stops when the session is revoked or the server restarts. Verified, content-addressed preview files use `public, max-age=31536000, immutable`. A browser or a shared cache can keep them after sign-out, so do not put a shared cache in front of `/_preview/`.

**MCP OAuth** is optional. Set `MCP_OAUTH_CLIENTS` through your service’s secret manager to an object keyed by `google`, `asana`, `hubspot`, `slack` or `github`. Each entry needs `client_id` and `client_secret`. The unprefixed variable takes priority. OAuth requests use `/usr/bin/curl` with the system trust store, TLS 1.2 or newer, fixed HTTPS destinations, an empty environment, no user curl configuration, no proxy and no redirect following. Forms and authorization headers go over stdin. Avoid live credentials in tests. These configuration variables are sensitive even when no bearer token appears on argv.

## Optional text-only turns

Set `BLOODYWERK_ENABLE_TURNS=1` and `BLOODYWERK_TURN_MODEL=provider/model` together. Supply provider credentials and endpoints in the trusted service environment supported by the host. Use a dedicated credential with provider-side spending limits. Configure an appropriate email or domain allowlist before giving clients access. Authorized turns transmit the prompt and prior conversation text to the chosen provider and may incur charges. A paired device shares the owner’s conversation history.

The server accepts a text prompt and optional project or thread IDs. It uses a per-profile working directory under `DATA_DIR/server/turn-work/`, even with `FOLDERS` configured. The host makes a single read-only model step without tools. The browser cannot supply model settings, secrets, endpoints, filesystem paths or tool grants through this endpoint. A scoped worker handles the provider while the server continues polling sockets. Only one turn can run at a time. See [API.md](API.md) for cancellation, limits and progress events.

## Optional managed cloud projects

Managed projects are disabled by default. Enabling account persistence or server turns does not grant machine access. A configured service can create billable Daytona resources. Use one active server for each backend and review the provider's quotas, retention policy and authorized accounts first.

This feature requires Google sign-in, an HTTPS public origin and no shared folder. Use the exact environment names below. Aliases and desktop settings cannot enable the provider.

| Variable | Required value |
| --- | --- |
| `BLOODYWERK_ENABLE_CLOUD_PROJECTS` | `1` to enable managed projects |
| `BLOODYWERK_CLOUD_ACCOUNTS` | Comma-separated 16-character lowercase hex account IDs from authenticated `GET /api/me` replies. Wildcards are rejected. |
| `BLOODYWERK_DAYTONA_API_KEY_FILE` | Absolute canonical path to a single-link regular file with mode 0400 or 0600, outside the state and web directories. Use a dedicated credential, distinct from operator, login and Google credentials. |
| `BLOODYWERK_DAYTONA_TOOLBOX_URLS` | Comma-separated exact HTTPS toolbox base URLs approved by the operator, including any service prefix and excluding a trailing slash. No arbitrary ports, userinfo, query parameters or wildcards. |
| `BLOODYWERK_ENABLE_CLOUD_EXEC` | Optional `1` for buffered and streaming commands and interactive terminals on directly created guest machines. Defaults to `0`. Terminals also need OpenSSL 3 at `/usr/bin/openssl`. The project workflow works with this disabled. |
| `BLOODYWERK_CLOUD_STOP_ON_EXIT` | Stops the project machines this process prepared or used when the server shuts down gracefully. On by default with managed projects. Set `0` to leave them running until the provider's idle stop. |

Access is account-specific. Check `GET /api/capabilities` with an account session. Cloud starts turned off for every account, also for a listed one. The user turns it on in Settings, which calls `updateSettings` with `{"featureFlags":{"cloud":true}}`. The server records this answer once per account. Until then it refuses every cloud operation with `CLOUD_PAUSED` and sends nothing to the provider. An account that used Cloud before this record existed has to turn it on again. Synced settings never count as the answer.

After that, upload or create a project with a public GitHub URL. Its first use in the cloud makes the machine. This includes opening a file, reading history or creating a worktree, and `setupCloud` with an empty file list does it ahead of time. Syncing, listing and opening a conversation never make one. An account that turned Cloud on can therefore create billable machines without a further question, and the provider receives its repository URLs, branches and folder names. Desktop folder bindings and Git transfers require a separate opt-in on the [desktop](../../packages/remote/README.md#cloud-host-requirements). The service never reads a desktop file or invokes a project command on the server host.

The server records a request with its private label before it asks the provider for a machine. If the answer is lost, the next use looks for that label and asks again only if the provider has no such machine. An open request counts toward the limit of eight. The server waits 90 seconds before it asks again or forgets the request, and answers `CLOUD_WAIT` meanwhile. A stop or deletion also covers any machine that a lost request made later under the same label. The server then prepares the repositories, or empty scratch folders for a project without Git. A clone enters the project's folder only when it is complete. The next use after an interruption reuses the machine and finishes it. One guest command can take 55 seconds, so a repository that needs longer to clone cannot be used. `ready` means that the project has a machine. There is no automated dependency installer or model setup thread. Removing a project never deletes its machine, because changes can exist only there. This holds for a deletion, a sync and a storage write. The provider's idle stop ends the machine, and it keeps counting toward the limit. `listMachines` then shows its handle, and `stop`, `delete` or `resetCloud` with the old project ID work, also while Cloud is turned off. A project that comes back with the same ID finds its machine again. Werk deletes the machine when the project is deleted with Cloud on. A project whose sources change keeps its machine, and the next use clones what is new. Use `resetCloud` to start again with a new machine, or when a folder has to hold another repository. Remove unused direct machines with the provider's `delete` operation. Disabling the feature alone does not delete provider resources.

The private storage index holds machine ownership, checkout metadata and the account's cloud switch. Client sync records cannot assign machines or set ownership labels. Provider keys stay in the configured file. Keep private storage backups protected. A failed provider or storage call can require inspection before retrying an operation. See [API limits](API.md#managed-cloud-projects) and the [provider implementation](../../packages/cloudproject/README.md).

[Managed conversations](API.md#managed-conversations) use an explicit guest checkout for file and Git requests. The account's cloud switch can pause access and request that its project machines stop. A graceful shutdown stops the project machines that this process used. It asks for all stops at the same time, checks ownership before each one and spends up to five seconds. It skips direct machines and never deletes resources. After a crash, an interrupted stop or a provider failure, check machine state before removing accounts or disabling credentials. A restart or workspace read alone never starts a machine.

## Data and deployment

The service creates `DATA_DIR/server` with mode 0700. In local mode it stores a versioned `registry.json` with account metadata and SHA-256 bearer digests, the owner profile in `owner/` (or `owner-<folder-digest>/` when a shared folder is configured), signed-in profiles in `accounts/<id>/`, isolated working directories in `working/`, and portable data in `sync/<id>/`. The registry allows 4,096 accounts and 4,096 device/session credentials with an 8 MiB limit. Tokens persist until revoked. Pending pairing codes and login attempts live only in memory. The process rejects malformed registries and insecure state directory modes. Once a directory has been initialized, local markers guard against silently recreating a missing registry or account index. Local data, including conversations, is sensitive and is stored in plaintext. As in Werk, provider keys and connector secrets are in `settings/auth.json` of each profile, and mod secrets in `settings/mod-secrets.json`, with mode 0600. They are encrypted with `N8N_WERK_SECRET_KEY`, the base64 of 32 random bytes. As in Werk, the server does not start without it. See [the key](../../packages/settings/README.md#key-for-the-server-and-werk). Use OS access controls and encrypted storage.

### Account persistence

Choose one mode with the following environment variables. Each name in the table takes the `BLOODYWERK_` prefix. Pairing requires local storage. Cloud persistence requires `SIGN_IN=google` or the isolated loopback test mode `SIGN_IN=local`. Leave `FOLDERS` unset. Use an independent database and bucket for each deployment.

| Authenticated health `storage` | Configuration | Registry and sync indexes | Thread, blob and scratchpad storage |
| --- | --- | --- | --- |
| `local` | No database or bucket configured | Local JSON | Local files |
| `postgres` | `DATABASE_URL_FILE` | PostgreSQL | PostgreSQL |
| `gcs` | `GCS_BUCKET` and `GCS_ACCESS_TOKEN_FILE` | GCS | GCS |
| `postgres-gcs` | Both sets of settings | PostgreSQL | GCS |

Cloud credential files must be absolute, single-link regular files of at most 16 KiB, with mode 0400 or 0600. Keep them outside all served or shared trees. For each credential configure one of the file or direct environment forms. The database URL is read on startup. The GCS client reopens the token file for each request, so a separate trusted service can atomically rotate short-lived access tokens.

PostgreSQL uses the system `psql` client. Use a dedicated database role with permission to initialize and own the `bloodywerk_store_v1` schema and create temporary tables. Superusers and roles that bypass row-level security are refused. Supply a `postgresql://user:password@host:5432/database` URL with correctly percent-encoded credentials through the secret manager. TLS defaults to `sslmode=verify-full` with the system CA bundle or `DB_CA_FILE`. Only a loopback database may opt into `sslmode=disable`. Custom `DATA_SCHEMA` values are unsupported.

GCS uses system curl and verified HTTPS to `storage.googleapis.com`. The bucket must already exist. Grant `storage.objects.get` and `storage.objects.create` under `bloodywerk/v1/`. GCS-only storage also needs `storage.objects.delete` to replace mutable registry and index objects. A format marker prevents switching an existing bucket between GCS-only and combined PostgreSQL modes. See the [cloudstore guide](../../packages/cloudstore/README.md) for grants, recovery and testing. No end-user request selects the endpoint. `GCS_API_BASE_URL` permits a loopback fixture for isolated tests. Never use it with production credentials.

Keep a persistent private `DATA_DIR` for all modes. A backend identifier is pinned in `DATA_DIR/server/backend`. Startup refuses to switch that directory to a different destination, silently fall back to local storage, or initialize a cloud backend over an existing local profile. Changes publish object bytes first, then conditionally replace a versioned account index or registry. A competing write returns HTTP 409. Read the latest state before retrying. Cloud registry reads authorize requests and periodically revalidate live streams. Loss of registry access clears cached account authority and requests cancellation of an active turn.

Use **one active server** per backend. The cloud adapter persists the account registry, sync indexes, histories, blobs and account scratchpads. It can populate an empty local cache from them. Each scratchpad uses one private object per account, checked against the previous index revision. The scratchpad limit is 64 MiB in cloud modes and 128 MiB in a local profile. Use `scratchpad.snapshot` to export active entries. A previous build’s machine-local scratchpad is never imported automatically into cloud storage.

The native host profile with its settings, working files and derived indexes still live on the service machine. Back up local and remote state consistently. Cloud writes and native host changes are separate commits. Remote immutable objects, including orphans from interrupted publication, are retained. Local compaction only cleans the local cache. Plan storage monitoring and backups accordingly.

### Packaging

The packaged runtime targets **Linux with glibc**. Build `dist/server` on a compatible Linux host and architecture using the command above. A macOS executable cannot run in these images. The Docker context contains only the executable. Review the image base and dependency versions before production use.

- `Dockerfile` creates a non-root Debian runtime with UID/GID 10001, system certificates, curl, Git, the PostgreSQL client, a loopback readiness check and a writable state directory. The default bearer file is `/run/secrets/operator` and the data directory is `/var/lib/bloodywerk`. Both can be overridden with the usual prefixed file and directory variables. The image honors an injected `PORT`.
- `docker-compose.yml` uses Linux host networking to bind the host’s loopback address. It drops capabilities, mounts a named state volume and a read-only operator secret, and uses a read-only root filesystem. Set `BLOODYWERK_OPERATOR_FILE` to an absolute path owned by UID 10001 with mode 0400 or 0600. Compose file-backed secrets can retain the original host ownership. Check access without making the file public. `.env.example` lists the interpolation variables.
- `Dockerfile.headless` is an extract-only image with `/opt/bloodywerk/server`. The target must supply a compatible runtime and platform tools. Verify the extracted executable with the smoke script before installing it.

The following commands build locally and check the Compose configuration. They do not start a service.

```sh
docker build -t bloodywerk-server:local apps/server
docker build -f apps/server/Dockerfile.headless -t bloodywerk-headless:local apps/server
BLOODYWERK_OPERATOR_FILE="$BLOODYWERK_TOKEN_FILE" docker compose -f apps/server/docker-compose.yml config --quiet
```

## Port map and scope

| Upstream `apps/server/src` | Blood implementation |
| --- | --- |
| `main.ts`, `env.ts` | `main.blood` and `config.blood` handle startup, lock, configuration and service layers |
| `http.ts`, `respond.ts`, `server.ts` | `http.blood`, `network.blood`, `routes.blood`, `rpc.blood` and `assets.blood` implement HTTP, SSE, API dispatch and file serving |
| `accounts.ts`, `account-gate.ts`, `account-hosts.ts`, `devices.ts`, `device-gate.ts` | `registry.blood` and `routes.blood` select identities, credentials and host roots |
| `sign-in.ts`, `mcp-oauth-proxy.ts` | `sign_in.blood` and `oauth.blood` implement login and provider exchanges |
| Authenticated turn extension | `turns.blood` and `turn_worker.blood` call `host.stream_server_turn` and publish progress through SSE |
| Managed projects and Daytona | `cloud_policy.blood`, `cloud_projects.blood`, `cloud_registry.blood` and `cloud_worker.blood` use the `cloudproject` package |
| PostgreSQL and GCS account storage | `backend.blood` delegates to the workspace’s `cloudstore` package |
| Storage and sync adapters used by `server.ts` | `store.blood`, `sync.blood`, `meta.blood`, `blobs.blood`, `workspace.blood`, `storage.blood`, `scratchpad.blood`, `records.blood`, `thread_log.blood`, `patch.blood`, `search.blood` and `recovery.blood` |
| `no-app.ts` and deployment files | Headless operation with optional trusted static files, local runtime images and native smoke checks |

This port uses its own file, database and object formats. It does not automatically import legacy data. Distributed event delivery, automatic job dispatch, hosted telemetry and a bundled browser app are outside this package. Socket I/O is nonblocking. Host RPC, storage and OAuth exchanges run synchronously on the poll loop and can delay other clients. The HTTP interface exposes a reviewed subset of host methods. See [API.md](API.md) for workspace conflict behavior and protocol differences.

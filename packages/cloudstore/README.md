# Cloud storage for the Blood server

`cloudstore` persists the account registry, the sync index for each account, and the immutable bytes referenced by that index. The server remains a single-writer service. Its private data directory still holds the process lock, host profiles, working files and local caches. Keep that directory on a persistent private filesystem.

## Select a backend

Use a dedicated database and a private bucket for each deployment. The first startup initializes the storage format. An invalid or partial cloud configuration fails closed. No cloud setting enables an implicit import of local or upstream data.

| Settings | Registry and account indexes | Thread and blob bytes | `Config.kind` |
| --- | --- | --- | --- |
| None | Server filesystem | Server filesystem | `from_env()` returns `.None` |
| `DATABASE_URL_FILE` | PostgreSQL | PostgreSQL | `postgres` |
| `DATABASE_URL_FILE` and `GCS_BUCKET` with a bearer token | PostgreSQL | GCS | `postgres-gcs` |
| `GCS_BUCKET` with a bearer token | GCS | GCS | `gcs` |

Prefix each setting with `BLOODYWERK_`. The package also reads `N8N_WERK_`, `N8N_LOOP_` and `ROKURA_` in that order after `BLOODYWERK_`. The first nonempty value for each setting wins. Use one prefix consistently. An example for combined storage follows.

```sh
export BLOODYWERK_DATABASE_URL_FILE=/run/secrets/werk-postgres
export BLOODYWERK_GCS_BUCKET=example-werk-private
export BLOODYWERK_GCS_ACCESS_TOKEN_FILE=/run/secrets/werk-gcs
```

Both secret paths must be absolute, single-link regular files with mode `0400` or `0600`, readable by the service user, and at most 16 KiB. Store them in private directories outside the web, shared project and server state trees. A final symlink is rejected. Each file contains one value, optionally followed by a newline. Direct `DATABASE_URL` and `GCS_ACCESS_TOKEN` settings also work. Configuring both forms of the same secret is an error. Prefer files to avoid inheriting secrets in unrelated child processes.

### PostgreSQL

Install a system `psql` and use a supported PostgreSQL release with stored generated columns and built-in SHA-256. PostgreSQL 17 was exercised with the disposable fixture below. Debian and Ubuntu provide `postgresql-client`. The client search checks `/usr/bin/psql`, `/usr/local/bin/psql` and standard Homebrew libpq locations. Keep the executable paths trusted.

Use a restricted login role without superuser privileges or `BYPASSRLS`. The role needs `CONNECT` and `TEMPORARY` on its database and ownership of `bloodywerk_store_v1`. Alternatively, grant database `CREATE` so it can create that schema. The application uses the standard PL/pgSQL language. An administrator can use these minimal grants for an existing database and login.

```sql
GRANT CONNECT, TEMPORARY ON DATABASE werk TO werk_app;
-- Run the next statement while connected to werk.
CREATE SCHEMA bloodywerk_store_v1 AUTHORIZATION werk_app;
```

A remote URL can look like `postgresql://werk_app@db.example.net:5432/werk?sslmode=verify-full`. Percent-encode any reserved characters in a username or password. Usernames may include an encoded `%40` for service-account logins. Omitting the password supports a local authenticating proxy. The database URL is read at startup. Restart after changing it.

- Connections default to `verify-full`. Use `DB_CA_FILE` for an absolute PEM trust bundle path. The default is `/etc/ssl/certs/ca-certificates.crt` when present, otherwise `/etc/ssl/cert.pem`.
- An explicit `?sslmode=disable` is accepted only for `127.0.0.1`, `[::1]`, or `localhost` pinned to `127.0.0.1`. A local Cloud SQL Auth Proxy can use `postgres://service%40project.iam@127.0.0.1:5432/werk?sslmode=disable`. The proxy must authenticate and encrypt the remote connection.
- Additional URI options, Unix socket paths, multiple hosts, custom `DATA_SCHEMA` and non-loopback plaintext are unsupported. Names use ASCII letters, digits, underscores, dots and hyphens, with `@` also allowed for usernames.
- Each operation starts `psql` with no startup file and no password prompt. Validated connection fields enter a clean libpq environment, including `PGPASSWORD` when needed. A process with permission to inspect another process's environment can read it. Use a dedicated OS user or a passwordless local proxy.
- A single typed `COPY FROM STDIN` row carries the tenant, comparison value, digest and base64 bytes. The payload never becomes SQL or a psql command. Transactions set `app.account_id` locally, force row-level security on both data tables and use `synchronous_commit=on`. A tenant predicate also appears in each data query. The service role is trusted to choose the tenant.
- Initialization takes a transaction-scoped advisory lock. The database records the object destination and refuses a later switch between PostgreSQL objects and a bucket or between different buckets. Keep `bloodywerk_store_v1` exclusively for the service. Initialization owns its tables, policies and public grants.

### Google Cloud Storage

Use a system `/usr/bin/curl` with `%header{...}` support (7.84 or newer), a system CA bundle and a writable private or sticky `/tmp`. Transfers use the JSON API at `https://storage.googleapis.com` with verified TLS 1.2 or later. Curl receives the Authorization header on stdin, discards stderr, ignores user configuration and proxies, and does not follow redirects. Uploads stream from an exclusively created mode-0600 file removed on success or failure. A private tmpfs limits residue if the process is forcibly terminated.

- Supply a short-lived OAuth access token. `GCS_ACCESS_TOKEN_FILE` is reopened for every request, so an external credential provider can atomically replace it before expiry. The package never contacts a metadata server or reads a service-account key.
- Grant `storage.objects.get` and `storage.objects.create` for the private `bloodywerk/v1/` prefix. GCS-only storage additionally needs `storage.objects.delete` for generation-matched replacement of mutable heads. Enable public access prevention and avoid lifecycle rules that remove live object versions.
- A `format` marker distinguishes GCS-only and PostgreSQL-backed manifests. The mutable names are `registry.json` and `accounts/<account>/index.json`. Immutable bytes use `accounts/<account>/objects/<sha256>`. Each complete key is encoded as one URL component.
- `GCS_API_BASE_URL` may also specify an exact HTTP or HTTPS origin with `127.0.0.1` or `[::1]` and an explicit port. Use this only for an isolated emulator with a synthetic bearer. Remote overrides, paths, redirects, queries, fragments and user information are rejected.

## Server contract

The package uses native Blood and the workspace `bw` dependency. `from_env()` needs `std.sys.Env` and `std.sys.Fs`. The other functions need `std.sys.Process` and `std.sys.Fs`. All fail with `cloudstore.Error` carrying a redacted `status` and `message`. The interface is an internal storage API, separate from host RPC dispatch.

| Function | Meaning |
| --- | --- |
| `from_env() -> Option<Config>` | Parse configuration. Public fields are `kind`, `identity`, `database_file` and `token_file`. The identity is a digest of the storage format, endpoints, database and bucket, excluding credentials. |
| `init(config)` | Check or create the GCS marker and initialize PostgreSQL when selected. Call before serving requests. |
| `load(config, account) -> Snapshot` | Read `json` and its opaque `revision` together. Both are empty only for a missing head. |
| `save(config, account, expected, json) -> str` | Atomically compare the expected revision and replace the document. An empty expected revision permits creation only. Returns the new revision. |
| `put(config, account, hash, bytes: [u8])` | Verify the hash, create immutable bytes or verify an identical existing object. |
| `get(config, account, hash, size: u64) -> Vec<u8>` | Restore exact bytes and verify size and SHA-256. Missing referenced bytes are an error. |

The empty account string addresses the registry for `load` and `save` only. All other account IDs are 16 lowercase hexadecimal digits. Object IDs are 64 lowercase hexadecimal digits. The registry limit is 8 MiB. Each index and object is limited to 64 MiB. The server applies additional domain and quota checks.

1. Load the account index and retain its revision unchanged. The index maps logical blob and thread names to digests, sizes and server versions.
2. Validate the new index in the server. Call `put` for every newly referenced object. A failed upload stops publication.
3. Call `save` with the observed revision and the complete JSON object. PostgreSQL uses conditional `UPDATE` or create-only `INSERT`. GCS uses `ifGenerationMatch` and reads `x-goog-generation` from the same media response as the data. Object creation always uses the create-only precondition.
4. Update local state only after success. A `409` means another commit won. Reload before resolving the conflict. A timeout after transmission can leave the outcome unknown. Re-read the head before retrying.

PostgreSQL stores the exact UTF-8 document bytes and a generated SHA-256 checksum. GCS validates returned name, size, generation and CRC32C on upload, and checks a returned CRC32C header on reads. Every fetched object is also checked against its content address. Malformed documents, duplicate JSON members and failed reads never turn into empty state. Errors expose only a generic message and status, with `400` for bad input, `409` for a conditional conflict, `500` for configuration, `502` for integrity errors and `503` for client or service failures.

## Compatibility and recovery

- The package adapts `packages/host/src/data/pg/server-sql.ts` and `pg-storage.ts` to the Blood server's sync index. Collections, documents, journals, tombstones, leases and logical revisions stay in that index. This is a separate storage format from Werk's relational tables. There is no automatic legacy migration, embedded PostgreSQL, connection pool, cross-instance session coordination or cross-account transaction.
- The JSON API corresponds to `gcs-blob-store.ts`. For `blob-sync.ts` behavior, the server owns allowed logical paths, local cache hydration, listing and deletion. Names never become paths in the cloud adapter. The server's manifest replaces bucket enumeration. No recursive host-directory scan, eager profile sync, metadata-token discovery or direct GCS prefix deletion occurs here.
- Removing a reference in a committed index makes it unavailable through that index. Old or failed-write objects can remain in storage. No background garbage collection runs. Retain immutable content for as long as a live or recoverable manifest references it. The package does not promise physical erasure.
- The registry and each index have independent compare-and-swap operations. The operator must run one active server per deployment. PostgreSQL and curl calls are synchronous and bounded by timeouts. Preserve the private host state directory separately. It contains local-only state that these cloud backups cannot recover.
- Back up PostgreSQL and the private bucket as applicable. Stop writers before a coordinated restore. Restore referenced bytes and metadata from compatible backups, check the storage identity, then restart and read the registry and representative attachments. Protect backups and local files with encryption and access controls. Storage formats here contain plaintext application data.

## Offline verification

With the pinned toolchain, dependencies and system curl already installed, run from the workspace root.

```sh
blood --frozen test packages/cloudstore --engine native
blood --frozen check packages/cloudstore
blood --frozen lint packages/cloudstore
```

The default tests exercise configuration, credential permissions, binary framing and actual curl requests against an in-memory Blood HTTP server on an ephemeral IPv4 loopback port. Its synthetic bucket checks URL encoding, authorization, generation preconditions, object integrity, token rotation and failure handling. The two marked PostgreSQL tests skip until explicitly configured.

On a Linux runner, provision Docker with a local Unix socket, the tagged `postgres:17-alpine` image in its cache, `postgresql-client`, OpenSSL, curl and Blood. The following command runs both PostgreSQL tests with verdict caching disabled.

```sh
./packages/cloudstore/scripts/test-postgres.sh
```

The script uses `--pull=never`, no existing volumes, a temporary database filesystem, a random port on `127.0.0.1`, a temporary TLS certificate and random SCRAM credentials. It checks the server's TLS session, refusal of a mismatched hostname and wrong password, restricted-role RLS, concurrent conditional writes and the combined GCS path. Its exit trap removes the fixture. Tests require a marker in each disposable database and ignore normal server settings.

Set `BLOODYWERK_CLOUDSTORE_TEST_SCALE=1` for either test command to exercise the full 64 MiB object limit. The regular transfer test is slightly over 2 MiB. No live bucket, personal database or real token is needed. No real Google endpoint was contacted in these checks.

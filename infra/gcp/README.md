# Private Bloodywerk server on Google Cloud

This Terraform root deploys the Linux x86-64 [Blood server](../../apps/server/README.md) on **one private Compute Engine VM**. Its separate ext4 Persistent Disk holds the entire service home. The VM can be replaced without replacing the disk. The default configuration creates the foundations only. It has no project ID, state bucket, account allowlist, public endpoint or credentials built in.

An authorized client opens an Identity-Aware Proxy (IAP) TCP tunnel to port 8443. Nginx on the VM terminates TLS and proxies to the Blood listener at `127.0.0.1:4317`. The VPC admits only the IAP TCP forwarding range on port 8443 to this VM. There is no external IP, SSH firewall rule, load balancer or public invoker. Cloud NAT provides outbound access for package installation and provider calls.

**Use a dedicated project for a single trust boundary.** IAP authorizes opening the tunnel. The server separately authorizes individual requests. A local process can reach an open tunnel, so use a trusted workstation and close it when done. Keep other workloads off this VM. Account separation is enforced by the application. Every profile shares the same OS user, so this design is unsuitable for mutually untrusted tenants with arbitrary code execution.

## Verify without cloud access

Use a direct Terraform CLI (tested with 1.9.0 and 1.13.5), Bash and jq. Run from the repository root.

```sh
bash infra/gcp/check.sh
```

The script copies just the module, dependency checksums, templates, examples and tests to a temporary directory. It runs recursive formatting checks, `init -backend=false -lockfile=readonly`, validation, speculative plans with a mocked Google provider, and syntax checks on the rendered boot scripts. It separately validates that the [Cloud Run reference](cloud-run.tf.example) refuses deployment. No cloud credentials, backend initialization or apply are required. If using `hashicorp/setup-terraform`, set `terraform_wrapper: false` so the test JSON is clean.

Initial provider installation contacts the Terraform registry unless `TF_CLI_CONFIG_FILE` points to a CLI configuration with a prepopulated filesystem mirror. For a disconnected runner, prepare a mirror for its platform from the checked-in lockfile in a connected build environment. Use an absolute path and omit any `direct` fallback.

```hcl
provider_installation {
  filesystem_mirror {
    path = "/absolute/path/to/terraform-mirror"
  }
}
```

Mocked plans check resource settings and guest configuration. They cannot establish actual IAM propagation, networking, private service access, quotas, guest boot or restore behavior. Test those in an isolated deployment before admitting users.

## Choose the layout first

| `sign_in` | Who can use it |
| --- | --- |
| `pairing` (default) | Authorized devices share the owner's profile. Use `storage = "disk"`. |
| `google` | Each Google account has separate host, working and sync directories. Supply `allowed_domains`, `allowed_emails` or both. Matching either list permits login. |

Local test sign-in, shared folders, extra host methods, model turns and a public browser app are disabled in this deployment. See the [HTTP API](../../apps/server/API.md) for pairing, PKCE and session handling. Keep operator credentials private even when using account mode.

| `storage` | Registry and sync indexes | Thread and blob bytes | Extra setup |
| --- | --- | --- | --- |
| `disk` (default) | Persistent Disk | Persistent Disk | None |
| `postgres` | Cloud SQL | Cloud SQL | Google sign-in, proxy image, database grants |
| `gcs` | Cloud Storage | Cloud Storage | Google sign-in |
| `postgres-gcs` | Cloud SQL | Cloud Storage | Google sign-in, proxy image, database grants |

Every mode needs the state disk for local profiles, settings, working files, locks and caches. Local mode also stores scratchpads there. Cloud storage persists each account’s scratchpad with its own workspace revision. Choose a fresh deployment for a different layout. The guest pins the sign-in and storage modes on disk, and the [storage adapter](../../packages/cloudstore/README.md) checks its destination. Changing variables does not migrate data. Never run two servers against the same database or bucket.

## Bootstrap

1. Use a fresh billing-enabled project with Service Usage enabled, an authorized deployment identity, a unique short service name and a compatible region and zone. The identity needs permission to use this project for API quota, enable APIs, manage the listed resources, IAM grants and custom roles, and attach the host service account. The optional budget requires billing permissions. Use short-lived workload credentials where possible.
2. Supply a separate private, versioned GCS **state bucket** with uniform access, public access prevention, restricted IAM and a recovery policy. Set `TF_STATE_BUCKET` and a unique `TF_STATE_PREFIX` outside the checkout. The module never creates its own backend. Protect state, plans and metadata since they can include email addresses, resource names and allowlists.
3. Choose a DNS name you control, a trusted TLS certificate covering that name, and a canonical origin like `https://werk.example.org:8443`. Replace all example values. Set `PROJECT_ID` in your shell to the same project as the tfvars. Run from the repository root.

```sh
cp infra/gcp/terraform.tfvars.example infra/gcp/terraform.tfvars
# Edit terraform.tfvars before continuing. Keep deploy_server = false.
terraform -chdir=infra/gcp init -lockfile=readonly \
  -backend-config="bucket=${TF_STATE_BUCKET:?}" -backend-config="prefix=${TF_STATE_PREFIX:?}"
terraform -chdir=infra/gcp plan
# Only after reviewing the plan and cost, create the foundations.
terraform -chdir=infra/gcp apply
terraform -chdir=infra/gcp output
```

The first phase already incurs storage costs and provisions any selected managed stores. It creates a dedicated VPC (`10.84.0.0/24`), the registry, identities, protected Secret Manager shells, a zonal disk and a regional snapshot schedule. Project APIs remain enabled on teardown. Check organization constraints and overlapping ranges before connecting this VPC to other networks.

### Supply secret versions

Secret values stay outside Terraform. Put the following files in a private directory outside the repository, with file names matching the keys from `terraform output -json secret_ids`.

| File | Content |
| --- | --- |
| `operator` | One newly generated random 32-byte bearer as 64 lowercase hex characters |
| `secret-key` | The base64 of 32 random bytes. It encrypts the secrets that the server saves. Keep it: with another key they can no longer be opened |
| `tls-cert`, `tls-key` | Full certificate chain and matching unencrypted PEM private key |
| `login` | Google mode only. An independently generated 64-character hex bearer distinct from the operator |
| `google-client-id`, `google-client-secret` | Google mode only. Web OAuth client values with the exact `google_oauth_redirect_uri` output registered |
| `mcp-oauth-clients` | Only with `enable_mcp_oauth = true`. The server's MCP OAuth JSON object |

For example, with `SECRET_DIR` set to that directory, use a private shell without tracing. The no-clobber setting protects existing files. Keep the operator file for secure provisioning. For Google mode run the same generator once for `login`.

```bash
set -euo pipefail
umask 077
(set -C; openssl rand -hex 32 > "${SECRET_DIR:?}/operator")
(set -C; openssl rand -base64 32 > "$SECRET_DIR/secret-key")
terraform -chdir=infra/gcp output -json secret_ids |
  jq -r 'to_entries[] | [.key, .value] | @tsv' |
  while IFS=$'\t' read -r name id; do
    gcloud secrets versions add "$id" --project="${PROJECT_ID:?}" --data-file="$SECRET_DIR/$name"
  done
```

Record the numeric versions returned. Each configured secret must have exactly one pinned version in `secret_versions`. The guest reads them on boot into private tmpfs files. Only the app's files are mounted read-only into the container. The TLS private key stays on the host. The key for saved secrets and the Google and MCP client settings enter the runtime environment from those files inside the container. Restrict host, process-inspection and Docker access accordingly.

### Build and publish

Build on **Linux amd64 with glibc**, Blood 0.0.25 and a Docker client already authorized for the registry. The image build copies a native binary. Selecting an image platform cannot convert a macOS executable. Set `RELEASE` to a unique tag for this immutable repository.

```sh
mkdir -p apps/server/dist
blood build server.main -o ./apps/server/dist/server
apps/server/scripts/smoke-headless.sh "$PWD/apps/server/dist/server"
repo=$(terraform -chdir=infra/gcp output -raw artifact_registry_repo)
docker buildx build --platform linux/amd64 --push --tag "$repo/server:${RELEASE:?}" apps/server
gcloud artifacts docker images describe "$repo/server:$RELEASE" \
  --project="${PROJECT_ID:?}" --format='value(image_summary.digest)'
```

Set `container_image` to the repository plus `/server@sha256:` and the actual 64-digit digest. Mutable tags and images from other repositories are rejected. For PostgreSQL, also mirror a reviewed, digest-verified Linux amd64 [Cloud SQL Auth Proxy v2](https://cloud.google.com/sql/docs/postgres/sql-proxy) image into the same repository as `cloud-sql-proxy`. Set `sql_proxy_image` to its fully qualified destination digest.

### Managed storage setup

Cloud SQL uses PostgreSQL 17 Enterprise, a private service connection, encrypted transport, IAM authentication, daily backups and seven days of point-in-time recovery. It has no public IPv4 address. The proxy binds only to `127.0.0.1:5432` on the dedicated VM. It authenticates as the host identity and encrypts the remote leg. The server's private, passwordless URL disables TLS only on this local hop.

Before first boot a database administrator must grant permissions to the exact `cloud_sql_iam_user` output. Connect to the `bloodywerk` database through an approved private administration path. Replace the double-quoted placeholder in both statements, preserving the quotes.

```sql
GRANT CONNECT, TEMPORARY ON DATABASE bloodywerk TO "IAM_USER_FROM_OUTPUT";
CREATE SCHEMA bloodywerk_store_v1 AUTHORIZATION "IAM_USER_FROM_OUTPUT";
```

Alternatively grant that role `CREATE` on its dedicated database to initialize the schema. Never give it superuser or `BYPASSRLS`. Terraform neither stores a database password nor executes SQL. The server uses `psql` in the supplied image.

GCS uses a private, versioned, dedicated bucket. An independent identity can read and create objects under `bloodywerk/v1/`. In GCS-only mode it can also replace the mutable registry and account indexes. The guest mints a one-hour token for this identity every 15 minutes and atomically replaces the private file read by the server. Host firewall rules block the app UID from the VM metadata HTTP endpoints. No service-account key is needed. Alert on failed refreshes.

## Deploy and connect

Set `deploy_server = true` in the same tfvars, along with the verified digests, named IAP members, HTTPS origin and secret version numbers. Review `terraform -chdir=infra/gcp plan`, then use `terraform -chdir=infra/gcp apply` for the reviewed deployment. Terraform completion does not prove guest readiness. First boot installs signed Debian packages, checks the entire blank disk before initializing it, pulls images and validates the TLS pair. Allow extra time for the first disk scan.

Use `terraform -chdir=infra/gcp output -raw iap_tunnel` to obtain the exact tunnel command. Run that command in a dedicated terminal and keep it open. On each client resolve the chosen hostname to `127.0.0.1` with a local DNS or hosts entry. Both the desktop and browser must use this origin. Trust the issuing CA. Keep TLS verification enabled.

```sh
origin=$(terraform -chdir=infra/gcp output -raw public_url)
curl --disable --noproxy '*' --fail --silent --show-error "$origin/healthz"
{ printf 'Authorization: Bearer '; cat "$SECRET_DIR/operator"; printf '\n'; } |
  curl --disable --noproxy '*' --fail --silent --show-error --header @- "$origin/healthz?verbose=1"
```

The first response should be `{"ok":true}`. Verify `signIn` and `storage` in the second response. The guest also checks them on loopback before starting HTTPS. Disk reports `local`. A wrong mode, unavailable registry or incompatible image fails readiness.

In Google mode Nginx replaces any client Authorization only on `GET /auth/start`, `GET /auth/google/callback` and `POST /auth/token` with the separate login bearer. All other requests retain the client's own bearer. The proxy never supplies the operator bearer. It enforces the configured Host, disables access logs and proxy buffering, rate-limits requests and allows 220 seconds between upstream reads, so that the first use of a cloud project can take the server's full 210 seconds. Use a bearer-aware client for protected resources.

## Operations and costs

- The x86 VM uses a disposable Debian 12 boot disk, a non-root container with a read-only root and a dedicated state mount. Systemd starts the server, TLS proxy and optional SQL proxy and token timer. Use an approved administrative path to inspect `bloodywerk-prepare`, `bloodywerk`, `bloodywerk-tls`, `bloodywerk-sql` and `bloodywerk-refresh` unit status. No shell access is granted by the tunnel role. Tunnel users also get project-level Compute instance lookup and listing permissions.
- To release or rotate, stage new immutable image digests or secret versions, update the pins and review the replacement plan. The old VM stops first. Expect downtime, disconnected streams and lost pending login/pairing attempts. Check readiness before retiring old versions. Rotating the operator token does not revoke existing device or account sessions. Schedule certificate renewal, guest patching and image rebuilds.
- Treat the service home, snapshots and remote records as sensitive plaintext application data. Restrict access to encrypted volumes and backups. The state disk defaults to 50 GiB. After an increase, restart the VM to grow ext4. Setting `deploy_server = false` removes the VM, ingress grants and NAT while preserving the disk and managed stores. The disk has Terraform `prevent_destroy`. Secret shells and Cloud SQL default to deletion protection. The bucket refuses forced destruction. Preserve independent backups even with these safeguards.
- Daily regional snapshots at 03:00 UTC are crash-consistent and normally retained for 14 days. They are retained on source deletion. For a coordinated backup stop the writer and protect the entire home and compatible remote state together. For a local recovery, create a separate deployment with the same sign-in mode, `state_snapshot` set to a same-project snapshot name and an equal or larger disk. Keep the original offline. The restore path refuses formatting. Managed recovery also requires the original backend identity and matching SQL and object generations. Rehearse recovery, check sessions and representative blobs, and revoke credentials revived from backups.
- Budget for disks, snapshots, container images, Secret Manager, VM uptime, Cloud NAT, egress and any managed storage. SQL is charged even while the VM is absent. GCS removes only archived versions at least 30 days old with at least three newer versions. Live objects and unreferenced immutable data can accumulate. Monitor growth. Optional USD budget thresholds at 50%, 90% and 100% send notifications and do not cap spending. The single-zone design has no automatic failover.

For permanent retirement, stop the writer first and verify recoverable backups. Plan removal of the database, bucket contents, secret versions and registry images explicitly. Disabling deletion protection takes a separate reviewed change. Dropping the disk's lifecycle guard also requires an intentional source change. Check for retained snapshots and remote state after cleanup. Deleting Terraform state alone leaves billable resources running.

## Upstream mapping

The original `n8n-io/werk/infra/gcp` registry, secret shells, managed PostgreSQL and object store, budget, outputs, example variables and mocked security plans map to [main.tf](main.tf), [managed-storage.tf](managed-storage.tf), [outputs.tf](outputs.tf), [terraform.tfvars.example](terraform.tfvars.example) and [tests](tests/). [server.tf](server.tf), [disk.tf](disk.tf), [network.tf](network.tf) and [guest templates](templates/) adapt deployment to the Blood runtime.

The [Cloud Run reference](cloud-run.tf.example) retains private ingress, invoker checks, a warm instance, CPU allocation, probes and the one-hour streaming timeout. It is excluded from the deployment and deliberately refuses a plan if copied into it. Cloud Run can overlap revisions even with a one-instance scaling limit. Its writable layer is ephemeral, and an object mount cannot provide the server's POSIX lock and rename guarantees. A future deployment needs durable host profiles, writer coordination, a separate runtime identity, protected secret delivery and an authenticated login gateway before switching. The upstream public binding, default tenant, generated passwords in state, legacy environment variables, release-time image drift and third-party sandbox settings are omitted.

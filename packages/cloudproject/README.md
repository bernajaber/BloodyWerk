# Managed cloud projects

This Blood library supplies the [account server](../../apps/server/README.md) and the [desktop account client](../remote/README.md). It has no independent host RPC surface. The desktop never receives a provider key. The account server binds every operation to an authenticated, explicitly allowed account.

## Operations

- `allocate(owner, project, size)` requests a private Daytona sandbox. The server saves the returned `Lease` in the owner's private index before calling `prepare(machine)`. Repeating setup reuses the same lease. The provider receives the standard `daytona-small`, `daytona-medium` or `daytona-large` snapshot, a 15-minute idle stop, one-day archive and five-day deletion intervals.
- `start`, `stop`, `destroy` and `preview` check the provider ID and server-created ownership labels. Managed previews require an HTTPS Daytona origin without an embedded bearer or query string. The raw provider interface uses opaque handles and only accepts machines created outside a project. Its optional buffered exec runs in the selected sandbox.
- `sources(project, binding)` validates supported GitHub forms and produces normalized repository identities. File-system roots use validated source names under `/home/daytona/workspace`. A registered desktop folder can supply a source ID, remote URL and branch. No local path is accepted as its repository identity.
- `prepare` clones public repositories, validates existing checkouts and assigns a sandbox-local Git identity. Setup never runs a repository script, copies secrets, forwards GitHub credentials or starts a model. The private `ready` field means that the checkouts were prepared. The public state is `ready` as soon as a machine is saved, and the next use finishes an interrupted preparation.
- `default_sources` gives a project without Git metadata empty folders from `scratch_sources`, and any other project its repositories. Only portable names and source IDs enter the project record. A scratch machine permits file access, reports `git:false` and cannot receive a Git transfer.
- Managed reads, search, saves, diffs and selected commits use the guest selected by the authenticated account. File contents travel as bounded download or upload bodies. A save checks the prior text and uses a temporary upload outside the checkout. The guest checks the destination again immediately before replacing it. Conflict replies contain the latest text for review. Use the [managed checkout client](../remote/CHECKOUT.md) to bind a request to a chosen account and worktree.
- `worktree_call` implements linked checkouts, labels, order, status, branch listing and switching, fetch, default-branch refresh, fast-forward pulls and branch integration. Worktree IDs select machine-private records. A freshly verified Git top level, shared Git directory, origin and branch must agree with those records. Merge and rebase require a clean single-repository target. Multi-repository operations can stop after a partial provider failure. Inspect status before retrying.
- `send_worktree` and `open_worktree` exchange a v2 incremental Git bundle and, on upload, a patch. IDs are preserved by Git. A download contains commits and a count of pending cloud files. It never contains the uncommitted cloud files. See [desktop transfer policy](../remote/README.md#cloud-host-requirements).

## Trust boundaries

The `Wire` service carries typed control-plane and toolbox requests. Only `Live` knows the operator's private file. It invokes `/usr/bin/curl` over verified HTTPS with an empty environment and disabled default config, proxy and redirects. The fixed control URL is `https://app.daytona.io/api`. Every toolbox base must match a complete operator-approved HTTPS prefix. Headers and bodies travel through stdin. The service checks for echoed keys and returns fixed local diagnostics on errors.

`RemoteTools` translates a closed set of Git, directory and transfer operations to the guest API. Input to the sandbox shell is quoted argument by argument. The server never executes the shell or opens a path taken from a provider request. `Progress` supplies cancellation checks and bounded startup messages. The server serializes provider mutations with its turn worker. A connection failure may leave an upstream operation already applied.

Direct file operations accept a guest path under the fixed workspace. They reject private names, verify directory components before creating files and refuse to follow a link when reading or replacing a file. A missing guest file returns `ENOENT`. This lets a remote client distinguish an absent file from a deleted machine.

Direct guest jobs require a separate operator opt-in for either buffered or streaming execution. Streaming creates a fresh provider session, checks that each cumulative log extends the last one, and sends only the new text to the requesting client. Cancelling or finishing closes that session with its own cleanup deadline. The account event feed never carries command output.

The same opt-in covers interactive terminals. `open_terminal` wakes the caller's direct machine, checks the folder and opens one WebSocket to the pinned toolbox. The caller pumps the returned `Terminal` and closes it with `hang_up`. `resize_shell` and `end_shell` are ordinary toolbox requests. `Live` runs `/usr/bin/openssl s_client` for the socket with an empty environment. It requires a certificate for the pinned host, sends the key over stdin after that check and drops a connection that repeats the key. An OpenSSL without host name checks refuses the options, so the terminal fails and no key is sent. The guest's default shell is used. Werk also installs zsh, which this package does not do.

See the [provider API](../../apps/server/API.md#provider-api) for limits.

The private index permits eight machines per account, eight sources per project and 32 linked worktrees per machine. This package currently supports public GitHub SHA-1 repositories, literal branch names and one repository per desktop transfer. It has no live agent setup thread, automatic dependency installation, Git push, browser automation or automatic secret deployment.

## Source mapping and verification

The lifecycle and toolbox transport follow Werk's `packages/sandbox/src/cloud/daytona.ts` and `remote-provider.ts`. Project, worktree and transfer behavior follows `packages/host/src/cloud/cloud.ts`, `cloud-move.ts` and `handlers/cloud-handlers.ts`. The account worker owns configuration, admission control, storage and event delivery.

Run `blood test packages/cloudproject --engine native --release` from the workspace root. Fixtures exercise the wire protocol over ephemeral loopback, disposable Git checkouts with synthetic bundles, linked worktrees, branch updates, ownership changes, cancellation and error handling. The terminal tests use a scripted socket and, on Linux, OpenSSL's own test server on loopback with a disposable certificate. No live cloud service, deployment or account is used.

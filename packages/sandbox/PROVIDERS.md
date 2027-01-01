# Sandbox providers

## Local workspace

The trusted host creates a `LocalWorkspace` with `local_workspace(mounts, options)`.
Each `WorkspaceMount` has a display name and an existing absolute directory.
Keep the instance private to the thread. `local_mounts` returns a copy of
the active bindings. `retarget_local` validates the entire replacement
before publishing it. A failed replacement leaves the workspace intact.
The default `.Checkout` relation treats matching mount names as moves.
Pass `.Unrelated` when switching projects, so matching names alone do
not suggest that a file moved to a different project.

`resolve_local` returns a `LocalLocation` containing a mount, a path relative
to that mount and its absolute spelling. A multi-root workspace requires a
name prefix or an absolute address inside one of the supplied roots.
`locate_local(boxed, ".")` returns all roots in host order. The no-follow
walk checks the stored directory identity and existing path components.
New files may have a missing suffix. The host must keep its roots stable
and call the regular file tools for the operation itself. For example, a
host can read one resolved path as follows.

```blood
let target = sandbox.resolve_local(boxed, requested)?
let ctx = sandbox.FileContext { cwd: target.mount.path.clone(), policy: "read-only" }
let input = "{\"path\":${bw.q(target.relative_path)}}"
let reply = sandbox.execute_in_session("read_file", input, ctx)
```

A path left behind after a move gets a correction naming the new checkout.
The most recent 128 moves are retained for diagnostics. Paths outside the
current roots remain unavailable after a correction ages out. No lookup
adds an approved folder. Bind consent to the active root and repeat the
policy check on every operation.

## Local isolation

`LocalOptions` selects the factory default and an optional request override.
`.Auto` requires Seatbelt on macOS and Bubblewrap on Linux. Represent a
request for no OS isolation with `.FilesOnly`. This disables command
preparation. `local_command_folder` checks that the host reports the
required backend, validates all current roots and verifies the requested
working directory. A replacement directory requires a new host binding.
This preflight never spawns a process. Commands of the agent take their
isolation from `AgentShell` instead. See [commands](README.md#commands).

`command_env` filters model key names in a supplied map. `machine_env`
copies only machine and locale defaults plus explicit values for one
request. Both operate entirely on the supplied data. `is_sandbox_denied`
classifies a completed result for diagnostics. It cannot retry a command.
`resolv_conf_bind_target` checks an already resolved name without reading
the host configuration or enabling network access.

## Private Seatbelt folders

`seatbelt_folders` builds a parameterized writable-folder rule for
inspection. Its existing `profile_root` must be owned by the current user,
with no group or other access. Keep all supplied mounts, the optional
private home and any selected Git stores under this root. The plan
includes future cache directory names without creating them. A Git
pointer can name only a host-selected store or one of its subdirectories.
The planner reads bounded regular metadata files through directory
descriptors and places paths in separate parameter values.

The rule is a fragment, with no execution or network grants. The production
command and build profiles remain independent of it. The native fixtures
inspect the folder parameters and use synthetic Git layout files inside
disposable directories. They do not run Git, a shell or a kernel sandbox.

## Typed boxes

`BoxProvider` supplies creation, start, stop, deletion, directory creation,
text writes, byte reads, stat and listing. `box_text` validates UTF-8.
Missing files report `ENOENT` on read and an absent stat. A provider
can omit the file kind by setting `directory_known` to false. In that
case a successful list call confirms a requested directory. The native
`MemoryBoxes` layer implements this interface entirely in memory. Each
layer owns at most eight independent volumes, each limited to 2,048
entries, 8 MiB of text and 4 MiB per file. Modification times advance
with successful writes. Stopping a volume retains its contents.
Dropping the layer discards all its volumes.

The host installs a provider explicitly. `ProviderRegistry` stores typed
constructors by kind and preserves registration order. A constructor can
build configuration data without acquiring any external capabilities.
This library includes no provider account, transport credentials or live
cloud connection.

### Cloud sessions

Install a `BoxProvider`, a `BoxCheckouts` implementation for repository
operations and a `CloudHost` observer for progress, saved IDs and retry
delays. Create a `CloudSession` with `cloud_session(options)`. Pass it
by mutable borrow to `cloud_read`, `cloud_write`, `cloud_run`, `stop_cloud`
and `destroy_cloud`. Retain the same provider across those calls.
Resolving a guest path alone starts no machine. Guest paths are
case-sensitive POSIX paths regardless of the host OS.

The first operation creates a box or wakes its saved ID. A wake can make
three attempts, waiting one and then two base delays. An authorization
failure ends the wake immediately. Only a confirmed gone box permits
replacement. A new ID is reported before checkout so failed preparation
can resume on the same box. A repository with no origin becomes a
persistent scratch folder. A selected view can restore a declared
worktree on demand. Main checkouts and views share one readiness state.
The host receives an empty progress event on completion or failure.

### Foreground provider calls

`BoxProcesses` and `BoxListener` are additional, explicit capabilities.
They supply opaque provider handles, timed polling, cancellation and
output callbacks. `local_box_run` filters a supplied environment using
`machine_env`. `cloud_run` resolves the working directory in the selected
view. The module has no implementation that spawns a host process.

Both adapters bound a capture to 32 MiB of incoming data and 131,072
polls. A call retains the tail of each channel and the start and end of
the combined output, with complete UTF-8 characters at both cuts.
Timeout reports an absent exit code. Cancellation of a direct program
reports `ABORT_ERR`. A failed open has no handle to release. After a
provider accepts a command, a stream failure never replays that command.

### Terminals

Install `BoxTerminals` only for a backend that supports terminal handles.
The host owns a `PtyRegistry` and supplies its trusted owner ID on every
operation. A successful open consumes a slot. Call `exited` on natural
completion, `kill` to retire one live handle or `close` to retire all of
an owner's handles. Closing the entire registry is safe to repeat. The
default is 16 terminals per owner with a total limit of 256 per registry.

Use `LocalTerminalOutput` to remove the initial terminal marker even
when it spans reads. It discards the terminal name. For remote streams,
feed byte chunks into `PtyStream` and call `finish` at EOF. Each record
is limited to 1 MiB. Keepalives produce no data. Losing the stream after
opening without an exit record reports exit code 1. For a socket backend,
call `connected` only on acknowledgement, then `socket_closed` at close.
Opening failures never emit a process exit. Tests use an in-memory
terminal and a disposable loopback peer. No host shell is installed.

### Daytona provider boundary

Create an options value with `daytona_options(control, proxy)` using
the host's selected HTTPS bases. Install `DaytonaBoxes(options)` over
`DaytonaTransport` and `CloudHost`. Box metadata must confirm the host's
proxy. The package has no implementation that makes a live request,
stores credentials or opens a cloud account. Its test transport uses
reserved test names, a virtual clock and scripted responses.

A start checks the guest file service even if box metadata says it is
running. A root stat returning 404 proves the service is reachable.
A stopped machine response stays distinct from a missing file. When
the control plane is stale the provider waits for the readiness deadline,
requests a start and checks again. The injected host performs each delay.
The default interval is one second and the toolbox deadline is 30 seconds.
Each waiting phase has a separate ceiling of 4,096 attempts.

The optional `DaytonaProcesses` layer uses `.Capture` for separate stdout
and stderr, or `.Streaming` for log snapshots. An unlimited request also
uses streaming. Each stream reads the final log after its exit status,
delivers only new text and closes the session on completion, cancellation
or failure. Five consecutive unsuccessful polls end a request. The
transport and host delays must share a monotonic clock.

`DaytonaTerminals` requires a separate `DaytonaSockets` capability. A
socket must acknowledge the requested terminal before it consumes a
registry slot. The backend owns its live transport and forwards its
events. Creation requests shared caches and a login shell. An unsuccessful
shell setup can be retried when the first terminal opens. Installation,
directory creation and execution remain typed requests throughout.

### Remote provider

`RemoteBoxes(remote_options(workdir)?)` adapts the remote storage RPC
to `BoxProvider` and `RemoteText`. Install a private `RemoteTransport`
and a `CloudHost` observer. The host supplies the workspace and owns
the connection. The RPC envelope contains the operation and arguments.
An HTTP 401 calls the transport's expiry handler. A refusal inside a
successful response stays a provider error. Directory creation is an
explicit host capability because the storage RPC has no mkdir operation.

`remote_run` and `remote_terminal` also require `RemoteStreams`. The
injected implementation owns the network resource for each handle and
must return from a receive within the caller's budget. Execution returns
the final result once and delivers only actual chunks to the listener.
An absent streaming endpoint permits one buffered RPC. A dropped stream
after the server accepts a command never causes a second submission.

The terminal is a linear value. Pump it from the host event loop and
use `defer close_remote_terminal(move terminal)` immediately after open.
Closing a live terminal requests a kill. Closing after natural exit or
unexpected EOF only releases the stream. The test peer uses the private
in-memory provider and fixtures with virtual time. The package contains
no remote server, credential exchange or connection to a real account.

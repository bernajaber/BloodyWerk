# Sandbox providers

## Local workspace

The trusted host creates a `LocalWorkspace` with `local_workspace(mounts, options)`.
Each `WorkspaceMount` has a display name and an existing absolute directory.
Keep the instance private to the thread. `local_mounts` returns a copy of
the active bindings. `retarget_local` validates the entire replacement
before publishing it. A failed replacement leaves the workspace intact.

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
This preflight never spawns a process. The existing OS launchers retain
their own command validation and fixed environments.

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

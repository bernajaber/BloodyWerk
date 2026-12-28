# File access and queue identity

## Additional read folders

A host can register a set of possible read locations with
`outside_reads(boxed, candidates)`. Keep the result private to one session.
The registry binds existing directory identities. Supply disjoint roots
separate from the active project. Model inputs cannot register a root.

For an absolute path, call `outside_folder(reads, boxed, path)` before a
read. A suggestion contains the directory to show on the approval card.
For a new file, the search starts at its nearest existing parent and ends
at the selected root. The nearest Git checkout takes precedence. Only the
presence of an ordinary .git file or directory matters. Its contents cannot
grant access elsewhere.

If the user explicitly approves the displayed folder, pass the suggestion
and the confirmed absolute name to `allow_read_folder`. A different name,
a different session, a changed project or a replaced directory invalidates
the response. Continue to enforce the session's tool restrictions and
saved permission rules on each call. A missing suggestion can also mean
that the path is unavailable. Use `locate_read` or `read_folder_text` for
the final decision. The latter uses the bounded text reader on the same
directory descriptor whose identity it verified. A grant does not modify
the project mounts or the working directories available to commands.

## Scheduling

`overlap_key` compares a supplied spelling for a specific platform.
`cloud_file_key` first resolves a name through the guest's selected view.
Neither takes a host filesystem capability. A Windows drive path folds
case throughout. For WSL, only the server and distribution fold case.

`local_overlap_key` compares POSIX aliases among registered roots. It
reads the link text from a pinned directory, checks each new target
against the registration and bounds the number of redirects. The missing
suffix of a future file is part of the key. Windows junction resolution
is unavailable. Never pass a queue key back as an authorized pathname.
The file tools continue to reject traversal through links.

## Managed Git status

`cloud_git_status` accepts a selected checkout root and a trusted process
provider. Only a fixed Git status request is supported. Install a private
`CloudGitAccess` capability to resolve the current grant for that exact
repository on each attempt. Returning `.None` makes the request anonymous.
The per-call Git configuration is limited to the selected HTTPS origin.
The host must keep the provider's environment private. The session retains
no header, the command listener receives no output and diagnostics omit
provider text. Native tests record only synthetic fixture values.

## Windows host helpers

`windows_inside` is a lexical comparison for absolute Windows and WSL
names. `windows_sandbox_args` formats a restricted helper's argument
vector. Neither opens a network share or launches a child.
`prepare_windows_shell` accepts a trusted command interpreter name and
a private staging directory supplied by the host. Windows callers must
protect this directory with an appropriate ACL. Multiline text goes into
a new .cmd file. Use `defer close_windows_shell(move prepared)` so the
registration releases its descriptor and removes the unchanged file.
These functions do not enable an unrestricted command fallback.

## Platform evidence at Werk 81ba23b4

The following registrations require separate runner selection. Their
presence in this table carries no pairing credit.

| Original path | Upstream registration lines | Platform and literal guard | Evidence still needed |
| --- | --- | --- | --- |
| `packages/sandbox/test/bubblewrap.test.ts` | 57, 92, 102, 135, 157, 173, 212, 248, 264, 306, 328, 363, 402, 447 | Linux, `linux` defined at line 21 as `{skip: process.platform !== 'linux'}` | Native Linux process and mount behavior inside an isolated CI fixture. Line 92 expects an unisolated default and line 135 includes explicit outside execution. The Blood command launcher preserves mandatory isolation. |
| `packages/sandbox/test/windows-compat.test.ts` | 63 | Windows, line 65 uses `{skip: process.platform !== 'win32' \|\| !windowsSandboxAvailable()}` | A Windows restricted helper, the Windows filesystem and real child process results. Preparing a batch file on macOS does not exercise that helper. |
| `packages/sandbox/test/provider-contract.test.ts` | 38, 80, 132 | Dynamic suite label at line 37. Factories at 170 and 181 select local boxes and their loopback RPC adapter. PTY support is conditional. | Separate selections for both providers, real file I/O, process cancellation and terminal lifetime. Private provider traces exercise protocol transitions only. |

Upstream Windows compatibility tests import the sandbox package and
use a disposable temporary directory. The restricted runtime registration
depends on helper availability even when a different test is selected.
The Bubblewrap fixtures also rely on local Git, Node, shell utilities,
namespace support and a private loopback listener. A skip or a provider
trace cannot establish that a native process ran.

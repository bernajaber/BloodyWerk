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

The combined scanner accepts literal platform comparisons and a boolean
alias. The shared skip object, availability predicate and provider
factory registrations above still need their own runner support.

## Private search results

Ordinary `execute_in_session` calls and searches of saved files retain
the 39,400 byte display budget. Review mode also caps the match count at
30. A foreground host with a live private output registry can request
`capture_search_output`. Only the checked search request and the larger
display budget reach workers. Each report and its structured records
have separate 128 KiB budgets. The report can also contain short notices
about truncation, skipped files or context. Incomplete matches and their
leading context are rolled back.

The host checks the turn, profile, project and cancellation again after
the workers join. It publishes results in request order. A report of
40,000 UTF-16 units fits inline. For longer text the model sees a prefix
of up to 36,000 units with a paging hint. A private file contains the
bounded report, including any truncation notice. If exclusive storage
fails, the inline fallback does not advertise a file. Standalone callers
can use `search_with_spill` with an existing registry and the same
workspace and folder selection.

Cancellation is checked before and after a search, including an empty
file or a glob that matches nothing. Directory searches check at each
directory and every 64 entries while collecting names. A stop during
collection takes precedence over a later timeout. The host checks again before
delivering a search of a previous spill. A cancelled turn cannot publish
even a short private match. A user stop reports `Search cancelled`.
Losing the registry denies access to the results and allows the turn to
continue. Command capture never changes the search budget on the same
file context.

A host can use `save_job_log` to register a completed, sanitized job log.
It can use `restore_outputs` to open a specific set of ordinary .txt files
in a protected legacy output directory. Neither API grants access by
basename alone. `spill_script_output` is for hosts exposing the named
script operations in the hint. The default formatter still names the
ordinary file tools.

## Disposable file providers

`DiskBoxes` stores a POSIX guest directory index in memory. A host supplies
a private profile outside the project. Every write creates a new immutable
block there. A single layer owns up to eight boxes. Each box can hold 8 MiB
of live data in up to 2,048 entries, with 4 MiB per file. The private block
store also caps lifetime writes at 256 blocks and 32 MiB per box, including
overwrites. Stop and start retain the volume. Destroy and scope exit clean
up unchanged blocks, leaving any replacement or unrelated file alone.

The provider tests use direct calls and private loopback sockets to carry
the RPC documents and responses. They do not start an HTTP server, contact
a cloud account, or implement an interactive terminal.

## Supervised mounted utilities

`run_local_utility` resolves a registered working directory, checks each
mounted root and reapplies the ordinary command policy. It accepts only
utilities supported by the existing launcher. Paths for the launcher,
environment and isolation profile are fixed by the host. Selecting
`.FilesOnly` prevents a launch. A missing required backend, changed
mount or mismatched working directory also stops the request. After
recreating a missing folder the host must select the root again.

The native tests use only temporary projects. Successful launches on
macOS use Seatbelt. Linux runs require Bubblewrap and working user
namespaces. A refusal where the launcher is unavailable exercises the
failure path and gives no success evidence for that host.

## Bounded foreground script syntax

The foreground evaluator accepts type-only interfaces, typed bindings,
simple assertions and immutable expression arrows over their parameters.
It supplies local data helpers for UTF-8 bytes, Latin-1 base64, JSON cloning
and HTTP or HTTPS URL fields and query parameters. These helpers have no
network capability. The public syntax tree and background interpreter keep
their existing grammar.

Within a single script, file edits in a `Promise.all` array keep source
order. Independent script sessions share the file queue installed by the
host. An unawaited listing cannot be iterated as a completed array. Native
file operations finish synchronously, so a JavaScript rejection observer
is outside this interpreter's scope.

## Read-only foreground scripts

An embedding host can call `scriptkit.script_reads` with a single project,
disjoint candidate folders, a call ID, optional saved rules and an optional
approval deadline. The result can be supplied to
`scriptkit.execute_read_script`. A missing or invalid selection declines
all file calls. The entry point requires the caller's task pool. Existing
script entry points keep their original service requirements.

The callback receives JSON approval requests and resolutions. A positive
answer to a request applies to the displayed folder and this invocation.
Return false to reject it. Results go directly back to the interpreter.
The callback never receives the file contents. Waiting for an answer pauses
the script's clock. The independent approval deadline and cancellation
remain in effect. A host with a blocking prompt must also watch its own
cancellation signal while the prompt is open.

The interpreter submits all tickets in a group before asking the user.
Two to four literal text reads, including a literal array mapped through
`fs.read`, can share one decision and run on the task pool. The interpreter
collects pages and records steps in argument order. Review pages stay
limited to 200 lines. A saved denial or a replaced directory still blocks
the read. A card that would need to describe a broader Git root than the
displayed parent is declined.

Outside grants apply only to text. Listing, search and image reads stay
inside the original project. The entry point provides no writes, commands,
catalog, history, background job or cross-invocation state. The normal
application host does not register additional folders implicitly.

If the task stops during a grouped read, a late approval resolves the
card as rejected. A fresh invocation asks again. The original
`packages/core/test/tools/run-script.test.ts` registration at line 3401
requires a separate outside write grant, a background stop and a failed
parallel branch. The read-only fixtures give no credit for that case.

## Private provider utilities

`DiskBoxes` supplies file operations alone unless the host also installs
`DiskUtilities` and the native process service. The box provider is a
trusted storage capability. The embedding host authorizes guest file
operations before dispatch. The supplied file context identifies the
project and applies the command policy when utilities are installed.

This adapter accepts one foreground utility at a time in the guest
workspace root. It supports
`echo`, `printf`, `true`, `false`, `sleep` and a single-file `cat`.
The regular launcher validates the request again under the host's policy.
Shell syntax, caller environment overrides and operations requiring a fresh
approval are unavailable.

A file read uses the immutable block selected at launch. The adapter
checks that block again before returning its bytes. It holds file output
until the utility succeeds so private block names cannot appear in a
diagnostic. Other commands can stream complete sanitized lines before
exit. Polling checks the current box generation. Stop, restart or deletion
invalidates the old handle. The caller must release the process on every
exit path. The foreground runner and provider teardown do this automatically.
The longest allowed lifetime is ten minutes, including for a request
without a shorter deadline.

The tests exercise native utilities directly and through a test-only
loopback peer. They cover a nonzero status from `false`, cancellation on
output, a silent sleep interrupted after 150 ms and a timeout. The exact
upstream shell sequence and `exit 7` remain separate synthetic traces.
No interactive terminal or shell is provisioned.

## Local branch queries on managed cloud workspaces

`cloud_git_branch` addresses an exact selected checkout or worktree and
uses the provider's existing process service. The only requests are
`git branch --show-current` and `git rev-parse --abbrev-ref HEAD`. The
first returns an empty name when detached. The second reports `HEAD`.
The operation uses no remote Git grant, has no user argument vector and
rejects multiline, oversized or failed replies.

The local test provider uses an offline origin in a disposable disk box.
Blood materializes its fixture file and HEAD in a temporary repository.
The standard read-only sandbox then runs Git there. The branch name in
the result is the output of that command. The fixture frame queue records
the requests and replays the captured bytes. Clone, commit and checkout
restoration are still provider simulations. No network origin is involved.

## Smaller review defaults

When creating a read-only script selection with `review` enabled, a host
may supply `scriptkit.ReviewPages` to start with a smaller number of text
lines or matches. Explicit page sizes still stop at 200 lines or 30
matches. A zero or oversized default fails selection. The default host
behavior and write restrictions are unchanged.

## Local drive queue names

On Windows, `local_overlap_key` compares a registered drive by components.
It checks the remaining relative path under the original directory
descriptor. Drive and directory case differences share the same queue
name. A missing suffix stays absent. This operation neither opens a UNC
share nor treats a reparse point as permission to follow it.

The drive and suffix parser has portable tests. Native drive lookups and
directory replacement checks run only on Windows. The existing POSIX
link test does not establish Windows junction behavior.

## Ordered local inspections

`run_local_inspection` accepts one to eight separate inspection commands
and uses `BoxListener` for progress and cancellation. Each command is
validated before the first launch. Only the fixed utilities `pwd`, `ls`,
`head`, `cat`, `grep`, `printf`, `echo`, `true`, `false` and `sleep` can be
selected. A step requiring a separate approval cannot run in a group.
Each launch rechecks the mounts and uses the same mandatory OS isolation
as an individual utility.

The first failure stops the group. All steps share one deadline. The
final report keeps up to 64 KiB by default. A host can request a smaller
or larger report up to 1 MiB. The total data sent to the listener also
stops at 1 MiB. A silent process is polled every 50 ms at most. The
cancellation result preserves previously delivered output and reports
exit status 137. A deadline instead reports a timeout with no status.

The native tests exercise separate `head`, `cat` and `grep` processes for
the parallel output case. They also distinguish cancellation on the ready
line from cancellation during the subsequent silent process. There is no
shell that interprets or chains those inputs.

## Reading a selected spill or log as text

A host can use `borrow_outputs` to select saved paths for a reader. Its
`read_output_text` operation returns the original UTF-8 in a success
envelope, including line endings and long lines. The operation verifies
the workspace, folder selection and exact file snapshot. It cannot open
a different output or fall back to the workspace. The file limit is
4 MiB. Offsets start at one. A zero limit requests the remaining text,
subject to the 200-line review cap.

The detached job fixture calls `save_job_log` explicitly when the command
finishes. It checks the registration beside an existing large spill and
a separate model turn's failed read. The host still chooses which
completed logs to save. This exercise does not enable automatic logging.

## Capturing ordered inspections

`capture_inspection_output` formats a complete supervised inspection as
a command result. It preserves the real exit status, including the last
command's unsuccessful status. It refuses a timeout, cancellation or
truncated capture. The streaming interface remains available for a
caller that needs progress or an incomplete result.

The parallel model fixture runs two turns against the same project. Its
only extra command binding recognizes the exact sample command from the
pinned test and selects two fixed inspections. No input is passed to a
shell. The search turn runs with read-only policy and the ordinary
non-review limits. Both turns keep the original call IDs.

The native host fixtures preserve the runner's `BW_TEST_REQUIRE_SANDBOX`
requirement before clearing the model environment. If set to `1`, a
missing launcher fails the test. A separate ephemeral review model sees
the 200-line read continuation, the 30-match ceiling and the context cap
of 20 with no output directory.

The outside read fixtures install a read-only script tool for their own
turns. They pass real sandbox review events back to the foreground and
persist the request before responding. One user response is delayed by
50 ms. A denied read uses a disposable sibling file. Both tests inspect
the next loopback model request and the stored events.

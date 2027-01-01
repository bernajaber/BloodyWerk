# sandbox

BloodyWerk uses this package for native model tool calls in one local workspace.
The host supplies the workspace, policy, review mode and approval decision.
Desktop file RPC, connector permissions, history, background jobs and the script
interpreter belong to their respective host packages.

See [sandbox providers](PROVIDERS.md) for host-selected mount aliases,
retargeting and private OS profile planning.

## Calling the package

The package depends on `bw` and `winfiles`. Blood 0.0.25 needs `ffi: Ffi {}`
for descriptor operations. The application entry point or test provides
`std.sys.Host`, `std.os.Libc` and `sandbox.FileSystem`. Public calls have no
`fails` effect. Windows uses [handle-relative NTFS saves](../winfiles/README.md)
and supports the ordinary read and edit policies. It rejects `run_command`
under every policy, including after an explicit approval.

```blood
pub fn definitions(policy: str, review: bool) -> str
pub fn requires_approval(name: str, input: str, policy: str) -> bool
pub fn execute(name: str, input: str, cwd: str, policy: str, approved: bool, review: bool) -> str
    needs { std.os.Libc, std.sys.Fs, std.sys.Process, std.sys.Clock, std.sys.Random, sandbox.FileSystem }
pub fn execute_in_session(name: str, input: str, ctx: sandbox.FileContext) -> str
    needs { std.os.Libc, std.sys.Fs, std.sys.Process, std.sys.Clock, std.sys.Random, sandbox.FileSession }
pub fn file_key(name: str, input: str, cwd: str) -> Option<str>

pub fn match_lines(pattern: str, ignore_case: bool, lines: Vec<str>, limit: u64) -> str
pub fn read_text(path: str, cwd: str, policy: str, review: bool, offset: u64, limit: u64) -> str
    needs { std.os.Libc }
```

`definitions` returns a JSON array of OpenAI Chat Completions function
descriptors. `execute` takes one JSON object as `input`. Success returns
`{"ok":true,"value":{"output":"…","summary":"…","meta":{}}}`. A refusal or
operational failure returns `{"ok":false,"error":"…"}`. Names are case-sensitive.
The decoder rejects duplicate decoded keys, unknown properties, wrong JSON types,
embedded NULs, unpaired surrogate escapes and arguments larger than 8 MiB.

For example, a host that has selected an absolute workspace can read page two
of a source file with this call.

```blood
let result = sandbox.execute("read_file", r#"{"path":"src/main.blood","offset":201,"limit":200}"#,
    cwd, "read-only", false, false)
```

### Authorization

| Action | `read-only` | `ask` | `auto` | `yolo` |
| --- | --- | --- | --- | --- |
| Read, list, search, or a command that only reads | Allow | Allow | Allow | Allow |
| Write, edit, multi-edit | Deny | Ask | Allow | Allow |
| Other command in the isolation | Deny | Ask | Allow | Allow |
| Dangerous command, such as `rm -rf`, `sudo` or `git push` | Deny | Ask | Ask | Allow |
| Command outside the isolation (`outside_sandbox`) | Deny | Ask | Ask | Allow |
| Folder outside the workspace | Ask | Ask | Ask | Allow |

These are the decisions of Werk. A saved deny rule wins over every cell. A saved
allow rule can answer an Ask. In `auto`, a model first reviews each command that no
saved rule settles and that does more than read, and each connector call that writes.
It can pass an Ask without a card, and it can also ask about a command that the table
allows. It never sees a denied command or one that leaves the isolation.

An unknown policy advertises zero tools and denies all execution and raw reads.
Review mode applies the read-only column to every policy, with at most 200 lines per
read and 30 matches or files per search. Every execution rechecks the policy,
arguments and path. Approval never overrides a denial.

`requires_approval` is a prompt hint. It returns true for the table's Ask cells
after argument and command parsing. A false return also covers invalid or denied
requests. This helper has no workspace or review parameter. Always call
`execute` for the final decision. Set `approved=true` only when the user has
approved this exact name, arguments, workspace and policy. Bind consent to one
call and discard it on changes. Approval data must come from the trusted host.
A noninteractive host must decline an Ask. The package has no prompt UI or
reusable approval tokens. The same public API covers all commands.

### Model tools

| Name | JSON arguments | Result details |
| --- | --- | --- |
| `read_file` | `path`, optional `offset` and `limit` | A supported image or numbered UTF-8 lines with one-based offset. Text defaults to 2,000 lines at most. Text `meta` includes `total`, `finalNewline`, `lineClipped`, `truncated` and, for a nonempty page, `readRange.{path,startLine,endLine}`. |
| `list_files` | Optional `path`, `glob`, `offset`, `limit` | Recursive, sorted paths relative to the selected directory. Offset is zero-based. Default 500, maximum 2,000. `meta` reports `total`, `offset`, `shown` and `truncated`. |
| `search` | `pattern` and optional `path`, `glob`, `ignore_case`, `literal`, `files_only`, `context`, `max_results` | Search one file or a directory. Context clamps to 20. Default and maximum 2,000 matches. `meta.matches` contains workspace-relative `{path,line,text}` rows with one-based lines. `files_only` gives `meta.files` instead. `count`, `skipped`, `truncated` and `lineClipped` describe the result. |
| `write_file` | `path` and `content` | Create missing parent directories and create or replace a regular file. `meta.bytes` counts UTF-8 bytes. |
| `edit_file` | `path`, `old_string`, `new_string`, optional `replace_all` | Literal, non-overlapping replacements. The old string must be nonempty, different from the new string and unique unless replacing all. |
| `multi_edit` | `path` and `edits` | Apply 1–100 edit objects to one file in order. Each sees the prior edit. Publish only after all succeed. Both edit tools report `meta.edits` and `meta.replacements`. |
| `run_command` | `command`, optional `cwd`, `timeout_ms`, `description`, `outside_sandbox` and `justification` | One shell command with combined stdout/stderr, then `[exit code N]`. `meta` includes `exitCode`, `elapsedMs` and `truncated`. A nonzero exit is a command result. |

The root is the default directory. File reads and edit results are capped at
4 MiB. Text must be valid UTF-8 without NULs. A full `write_file` may replace an
existing regular file without first decoding its previous contents. Read lines
clip at 2,000 bytes, keeping valid UTF-8 boundaries. Read and list pages reserve
39,872 bytes for their rows and give continuation offsets when needed. Limits
refer to decoded text before JSON escaping.

For a selection of project folders the host can pass
`FileContext { cwd, policy, folders: .Some(["api", "web"]) }` to
`execute_in_session`. Select one to 32 existing, distinct child directories.
One child becomes the file root. With multiple children, prefix file paths
with a folder name. A root listing or search then visits the selected folders
in host order, sorting within each one. All selections share the ordinary
traversal and result limits. A listing under `web` omits the `web/` prefix.
An empty selection fails. The default `.None` keeps the original workspace.
This selection is for file tools only. The host must bind approval to the
selection and use the effective single root when asking for a scheduling key.

A file tool can also name a folder outside the workspace, as in Werk.
`outside_action` returns the card for it, or `null`. After a yes, the host calls
`FolderGrants.allow`, and `bind_outside` binds the call to that folder. The folder is
the Git repository that holds the path, or else the folder of the file. The
permission covers that folder and one thread and ends with the program. The desktop
starts a worker for each answer, so its workers share `desktop-folders.json`, which
only the same run of the app accepts. A link that leaves the workspace or an allowed folder needs its own card.
After the thread moves to another checkout in the middle of a turn, a path into the
checkout that it left is refused until the turn ends or the thread moves back. The
host keeps these folders in `LocalShell.left`. No answer, rule or mode opens them.
Protected names, such as `.git`, `.env` and private keys, stay refused for file
tools in every folder. Windows does not offer outside folders.

`read_file` recognizes PNG, JPEG, GIF and WebP by their leading bytes. It
returns the description in `value.output` and one entry in `value.images` with
`mediaType` and standard base64 `data`. The image limit of 3,750,000 bytes
keeps the encoded data within 5,000,000 characters. The package does not
decode pixels or validate the entire image. Text-only callers should check
for `images` before reading line metadata. Other binary files with NULs
produce a refusal with the file size. Raw text reads and edits still require
valid UTF-8 without NULs.

An unchanged single edit fails before it queues or reads the file. A failed
literal match may include a nearby line to help locate stale text. The hint
uses the first nonblank line of the old text and up to five following lines.
It considers at most 4,096 candidate lines starting in the first 512 KiB of
the file. Matching and replacement still use the complete original strings.

### Large non-script output

The host can opt into saved output for one file session. Supply an existing,
private disposable directory outside the workspace. On macOS and Linux the
current user must own it and group and other access must be disabled. The
host owns cleanup of its directory. Keep the returned handle for exactly
the session that created it.

```blood
let ctx = sandbox.FileContext { cwd, policy: "ask" }
if sandbox.open_outputs(ctx, disposable_directory) is .Some(files) {
    defer sandbox.close_outputs(move files)
    let preview = sandbox.spill_large_output(files, text,
        sandbox.OutputOptions { id: "call/1", preview: .Ends })
    let result = sandbox.execute_with_outputs("read_file", page_request, ctx, files)
}
```

`open_outputs` returns `.None` if the directory cannot be used. For ordinary
calls without a handle, continue to use `execute_in_session`. Only
`read_file` and `search` via `execute_with_outputs` may follow an exact
registered path with the same workspace and folder selection. A directory
descriptor anchors each lookup. The saved file's identity and metadata
must still match. Listing and writing get no additional paths. A command can
read the saved files: Bubblewrap shows the folders in `LocalShell.outputs`
read-only, and the other isolations do not hide them.

`spill_large_output` keeps up to 40,000 UTF-16 units inline, minifying
valid JSON objects and arrays when that saves space. Set `max_chars` for a
smaller threshold or `force` to save short output. The default `.Start`
preview keeps the first 36,000 units. `.Ends` keeps the first 9,000 and
last 27,000. Both cuts preserve complete Unicode characters. Saved JSON is
pretty printed when it fits. The scope allows up to 256 files, 4 MiB each,
and 32 MiB total. A duplicate name, exhausted budget or failed save returns
bounded text without a file reference. The API leaves existing model calls
unchanged unless the host opts in.

### Script helpers

`read_text` returns `bw.ok(bw.q(text))` with original line endings, no numbering
and no line clipping. Offset starts at 1. A zero limit reads through EOF subject
to review mode. Reading beyond EOF returns the empty string. The same workspace,
file type and 4 MiB limits apply.

`match_lines` returns `bw.ok` containing zero-based indices in input order.
Zero requested results gives `[]`. The limits are 1,000,000 input strings,
4 MiB each, 32 MiB total and 10,000 returned indices. Both helpers return
`bw.err` on errors. Neither is advertised to a model as an extra capability.

### Search and traversal

The native line matcher accepts literals, alternation, grouping, noncapturing
groups, character classes, `.`, anchors, word boundaries, the common digit,
space and word shorthands, `*`, `+`, `?`, counted repetitions and a leading
`(?i)`. It supports simple Unicode case folding with ASCII shorthand classes
and word boundaries. Lookaround, backreferences and Unicode property escapes
are unsupported. Use `literal=true` for exact text. The matcher has a
1,024-byte input pattern limit, 1,024 program states, 24 nested groups,
repetition counts through 128 and a 100-million-step work budget. It evaluates
parallel automaton states without recursive backtracking.

Globs accept `*`, `**`, `?`, classes and simple brace alternatives. Patterns
without a slash match a basename. Directory traversal reads nested `.gitignore`
files starting at the selected directory and supports comments, negation,
leading slash anchors and directory-only rules. It omits `node_modules`, `dist`,
`build`, `.turbo` and `.next` by default. Ignore rules are discovery filters.
Explicitly named regular files can still be read. Global and parent ignore files,
Git-specific quoting, escaped spaces and full ripgrep syntax are outside this
subset. Globs are limited to 256 bytes, ignore files to 64 KiB each and active
rules to 256. Invalid patterns and exhausted budgets report errors.

Traversal allows 50,000 examined entries and 8 MiB of collected path names.
List and search check a 15-second monotonic budget during traversal. This is
cooperative and cannot interrupt a blocked filesystem call. Directory search
skips binary or oversized files with a count, stops at 32 MiB of file data and
marks partial results. Search renders up to 39,400 bytes of rows, with 300-byte
line previews and at most 128 KiB of structured records. Structured match text
clips at 2,000 bytes. Use `read_text` for the exact line when `lineClipped` is set.

## Trust boundaries

### Files

The host must select a stable, trusted, absolute workspace directory on a local
filesystem. macOS and Linux support commands and file tools. On Windows a local
drive path supports read, list, search and policy-controlled NTFS edits. Windows
path checks exclude junctions, unsafe leaf names, drive roots, streams and
short-name aliases.
A filesystem root, a symlink in the workspace path and unsupported platforms
are refused. On macOS, the standard `/tmp/` and
`/var/` aliases expand to their fixed `/private` locations. Model paths can be
relative or absolute within the same root. They cannot contain parent
components, backslashes, control or directional formatting characters, `.git`
or private `.bw-sandbox-` staging names. Named file and utility operands also
exclude common credential paths such as `.env`, `.env.*`, `.ssh`, `.config`,
`.aws`, `.git-credentials`, `credentials.json`, `secrets.yaml`, private key
names and certificate or keystore suffixes. See `private_key` in `paths.blood`
for the exact list. This is a filename policy. A secret placed in an ordinary
source file is visible to a tool that can read that file. The limits are 4,096
bytes, 64 path components and 255 bytes per component.

On macOS and Linux, file tools walk from directory descriptors one component
at a time with `O_NOFOLLOW`. They reject cross-device traversal, links (including hardlinked
files), directories as file operands, FIFOs and other special files. Directory
discovery skips links. Reads check identity and metadata before and after I/O.
For concurrent calls provide `sandbox.FileSession` once and use
`execute_in_session` with a `FileContext` containing the same host-supplied
`cwd`, `policy`, `approved` and `review` fields. The last two default to
false. The six-argument `execute` shares the same queue within the supplied `FileSystem` scope.
`file_key` returns the normalized absolute lexical key for a valid file
tool input, folding case on macOS and Windows. A missing key means the
host cannot assume independence. Keys neither access nor authorize files.

Each `sandbox.FileSession` provider orders writes and edits to the same
normalized file. It holds up to 256 active or waiting calls. A wait times
out after 15 seconds. A cancelled native task leaves the queue before it
reads. A call that has begun editing finishes its own publication or cleanup.
Provide one instance across calls that should share this ordering.

Writers in the same provider share a nonblocking lock on the containing
directory. They can read and prepare edits to different files concurrently.
Publication serializes staging, snapshot checks and rename or no-clobber
link in that directory. A caller contending with another provider or process
gets an error and can re-read before retrying. New
files and directories start with at most `0600` and `0700` permissions.
Replacement preserves ordinary permission bits and drops set-ID bits. Ownership,
ACLs, extended attributes and other inode metadata can change.

Publication is atomic for one file. There is no transaction across files or
rollback of newly created parent directories. Cleanup after a failure is best
effort. A crash can leave a staging entry. Advisory locks coordinate cooperating
file tools only. A process with its own filesystem access could still move a
directory or replace a destination during the final publication window.
Do not use a workspace controlled concurrently by a hostile local process, one
containing untrusted bind mounts, or a tree containing credentials that a model
must never read. Ignore files do not provide access control. Treat filenames,
file contents and command output as untrusted data when displaying them.

### Commands

`run_command`, `sh()` in a script and background jobs run one command in the
person's shell (`$SHELL`, or `/bin/sh`). Pipes, redirects, `&&`, loops,
expansion and here-documents work. Use `cwd` for a folder of the workspace or one
that the person allowed.

```json
{"command":"cd src && grep -rn TODO . | head -n 20"}
{"command":"npm test","timeout_ms":180000}
{"command":"git add -A && git commit -m 'Fix the total'"}
```

`approval_policy.blood`, `approval_readers.blood` and `approval_scan.blood` read the command and decide before anything
starts. They port Werk's `approval-policy.ts` and `shell-scan.ts`, so a command gets
the same answer in both programs. The decision uses only the text. As in Werk:

* a search such as `grep -r` and a read of `.env` or a key are commands that only
  read, so **the model can see secrets stored in the project**
* `grep -r 'git push' .` asks in `ask` and `auto`, because the text contains a
  dangerous command, although this one only searches
* an allow rule covers a chain only when every part is safe or covered by a rule.

| Platform | Isolation |
| --- | --- |
| macOS | `/usr/bin/sandbox-exec`. Writes are limited to the workspace, allowed folders, temporary folders and tool caches in the home. A command can read the other files of the person. |
| Linux desktop | `/usr/bin/bwrap` is required. The home and the temporary folder are private. Only the workspace and allowed folders are writable. Without Bubblewrap the command is refused. |
| Any, turned off in Settings | None. An `outside_sandbox` request then changes nothing. |
| Linux server and `werk` | None, as in Werk. Commands run with the permissions of the user. `werk` prints one warning line. |
| Windows | Commands are unavailable. |

* **Network:** the thread or the settings choose full (the default), Git ports or off. Linux cannot filter ports, so its Git choice stays off. Without
  isolation this setting has no effect.
* **Git:** `.git` belongs to the workspace, so `git add` and `git commit` work, and
  hooks of the project run. A linked worktree keeps its Git folder elsewhere. On
  macOS a command can write there too. In Bubblewrap it can only read it, until the
  person allows the folder of the main checkout.
* **Outside the isolation:** with `outside_sandbox: true` the model asks to run one
  command without limits and gives a `justification`. Each one needs its own decision.
* **Environment:** the command gets the environment of the host, without the
  variables whose name ends in `_API_KEY`, as in Werk. Other secrets there stay visible.
* **Folder rules:** "Always" on a folder card saves a rule for this project only.
  Subagents that wait for the same folder share one card. The rules of a bot come
  before the user's own, and a refusal in either list wins.
* **Limits:** a command has at most 16,384 bytes, which Werk does not limit.
  A background job has no time limit, but ends with its turn. `timeout_ms` is 120,000 by default, from 1,000 through 600,000. At the
  deadline or on Stop the whole process group ends. The preview keeps the start and
  the end of a long output.

A missing launcher never causes a retry without isolation. OS launchers use paths,
so a hostile process that replaces a folder during the launch is outside this
guarantee. Neither platform limits memory or disk use. Treat command output as
untrusted data.

## Upstream mapping and verification

| Werk source | Blood implementation |
| --- | --- |
| `packages/sandbox/src/{local-sandbox,env,seatbelt,bubblewrap,capped-buffer}.ts` | `paths.blood`, `files.blood`, `command.blood`, `agent_shell.blood`, `agent_commands.blood` and `folder_grants.blood` |
| `packages/core/src/control/policy/{approval-policy,shell-scan,approval-flow}.ts` | `approval_policy.blood`, `approval_readers.blood`, `approval_scan.blood`, `command_review.blood` and `execute.blood` implement decisions and enforcement. The host owns consent prompts and persistence. |
| `packages/core/src/control/capabilities/tools` | `tools.blood`, `files.blood`, `edits.blood`, `walk.blood`, `glob.blood`, `pattern.blood`, `match.blood`, `search.blood` and `script.blood` |
| `packages/core/src/execution/{sandbox,tool-output,jobs}.ts` | `command.blood` and `progress.blood` provide synchronous calls and command previews. `output.blood` saves non-script output in a host-provided directory. The host owns background jobs and directory cleanup. |

Known differences from Werk: file tools refuse protected names such as `.env`
and `.git`, and a program that runs on Windows refuses commands. Cloud providers,
PTYs, persistent rule storage and extra mounts are outside this package. The
separate script interpreter can call the host-only helpers.

From the workspace root with Blood 0.0.25 installed, run the package tests
and the workspace checks.

```sh
blood test packages/sandbox
blood test packages/sandbox --release --guard
blood check packages/sandbox
blood lint packages/sandbox
```

Tests use disposable temporary directories. They run real shells in the isolation
of the system, and check the permission policy, outside folders, Git commits,
capture limits and deadlines. A missing launcher or disabled Linux user namespaces
must cause a refusal. The kernel tests check that and skip the launches. Set
`BW_TEST_REQUIRE_SANDBOX=1` on a capable CI runner to require the real launcher.

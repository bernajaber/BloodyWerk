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
    needs { std.os.Libc, std.sys.Process, std.sys.Clock, std.sys.Random, sandbox.FileSystem }
pub fn execute_in_session(name: str, input: str, ctx: sandbox.FileContext) -> str
    needs { std.os.Libc, std.sys.Process, std.sys.Clock, std.sys.Random, sandbox.FileSession }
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
| Read, list, search, inspection utility, local Git inspection | Allow | Allow | Allow | Allow |
| Write, edit, multi-edit, `touch`, `mkdir`, `sleep` | Deny | Ask | Allow | Allow |
| Single-file `rm`, `cp`, `mv` | Deny | Ask | Ask | Allow |
| Project compilation, Make, Blood, Python or a freshly built test | Deny | Ask | Ask | Ask |
| Unsupported command, outside workspace, sandbox bypass | Deny | Deny | Deny | Deny |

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
The host must ask interactively before any project build or test, even under
`auto` or `yolo`. A noninteractive host must decline. The package has no
prompt UI or reusable approval tokens. The same public API covers all commands.

### Model tools

| Name | JSON arguments | Result details |
| --- | --- | --- |
| `read_file` | `path`, optional `offset` and `limit` | A supported image or numbered UTF-8 lines with one-based offset. Text defaults to 2,000 lines at most. Text `meta` includes `total`, `finalNewline`, `lineClipped`, `truncated` and, for a nonempty page, `readRange.{path,startLine,endLine}`. |
| `list_files` | Optional `path`, `glob`, `offset`, `limit` | Recursive, sorted paths relative to the selected directory. Offset is zero-based. Default 500, maximum 2,000. `meta` reports `total`, `offset`, `shown` and `truncated`. |
| `search` | `pattern` and optional `path`, `glob`, `ignore_case`, `literal`, `files_only`, `context`, `max_results` | Search one file or a directory. Context clamps to 20. Default and maximum 2,000 matches. `meta.matches` contains workspace-relative `{path,line,text}` rows with one-based lines. `files_only` gives `meta.files` instead. `count`, `skipped`, `truncated` and `lineClipped` describe the result. |
| `write_file` | `path` and `content` | Create missing parent directories and create or replace a regular file. `meta.bytes` counts UTF-8 bytes. |
| `edit_file` | `path`, `old_string`, `new_string`, optional `replace_all` | Literal, non-overlapping replacements. The old string must be nonempty, different from the new string and unique unless replacing all. |
| `multi_edit` | `path` and `edits` | Apply 1–100 edit objects to one file in order. Each sees the prior edit. Publish only after all succeed. Both edit tools report `meta.edits` and `meta.replacements`. |
| `run_command` | `command`, optional `cwd`, `timeout_ms` and `description` | One sandboxed operation with combined stdout/stderr. `meta` includes `exitCode`, `elapsedMs`, `truncated` and `outputLimitReached`. A normal nonzero exit is a command result. |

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
must still match. Listing, writing and command execution get no additional
paths.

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

`run_command` accepts one line of up to 16,384 bytes, at most 128 words including
the executable and at most 8,192 bytes per word. The tokenizer understands
single and double quotes and backslash escaping. No command string goes through
a shell. Expansion, redirects, command substitution and background execution are
unavailable. Use `cwd` for a workspace subdirectory. File operands must be
relative to it and appear after options.

* Inspection utilities include `pwd`, `ls`, `cat`, `head`, `tail`, `wc`, `stat`,
  `sort`, `uniq`, `grep`, `diff`, `cmp`, `nl`, `du`, `od`, `cut`, `find` and `sed`.
  The option allowlist is in `policy.blood`. For example, `sed -n '1,20p' file`
  and `find . -type f -name '*.ts'` are supported. Input file sizes total at
  most 32 MiB for commands that read contents. Metadata operations have a
  process deadline. Directory tools can reveal names and sizes that native
  discovery filters omit.
* `echo`, `printf`, `basename`, `dirname`, `true`, `false`, `yes` and argument-free
  `env` also run with inspection permissions. `printf` accepts bounded widths and
  precisions. `head`, `tail` and `cut` counts have at most six digits.
* `sleep` takes whole seconds. `mkdir` and `touch` take one path. `cp` and `mv`
  accept two file paths. `cp` inputs are capped at 4 MiB. `rm` accepts one
  regular file and never forwards recursive flags. No recursive directory
  deletion, arbitrary project executables, general-purpose interpreter commands,
  package installation or network-enabled tools are available. OS utility
  mutations lack the atomicity of native file edits.

Utilities come from fixed absolute paths in `/bin` or `/usr/bin`.
The host supplies no interactive stdin and replaces the child environment with fixed
path, locale, timezone and dummy home values. Never pass credentials in command
arguments. Commands use a real operating-system sandbox with network disabled.

| Platform | Enforcement |
| --- | --- |
| macOS | For utilities, `/usr/bin/sandbox-exec` applies a deny-default Seatbelt profile. It permits the selected executable, system runtime libraries, workspace reads and required system queries. Mutations permit writes to the named target and the source for `mv`. Host paths are separate profile parameters. |
| Linux | `/usr/bin/bwrap` needs working user namespaces and support for `--disable-userns`. Bubblewrap unshares namespaces, drops capabilities, mounts system runtime paths read-only and maps the project at `/workspace`. Only utility mutations receive a writable checkout bind. Project workflows get a separate copy. |

The host must trust the system launchers, utilities and runtime directories.
Before launch the package validates named operands using descriptors and
rechecks the root and working directory identities. OS launchers still consume
paths. A hostile process racing launch is outside this guarantee. The Linux
mutation mount covers the whole selected workspace, so its argv validation is
part of the boundary. Neither platform imposes an independent process memory or
disk quota. Keep unrelated host descriptors close-on-exec.

The default command timeout is 120,000 ms, configurable from 1 through 600,000.
Blood terminates the process group at the deadline or the 1 MiB combined
capture ceiling. The model preview strips complete ANSI CSI and OSC sequences
and keeps the last redraw of each progress line. CRLF counts as one newline.
The preview retains the beginning and end of captured output
when it exceeds 39,872 bytes. A missing or rejected launcher never triggers a
direct retry. The compatibility fields `outside_sandbox=false` and
`justification` grant no permissions. `outside_sandbox=true` always fails.

### Read-only sequences

`run_command` accepts 2 to 16 commands joined by `|`, `&&`, `||` or `;`. Quoted
operators stay data.

```json
{"command":"cd src && grep -n TODO app.ts | head -n 20"}
{"command":"git log --oneline | wc -l; git status -sb"}
```

* Every step must be an inspection utility or local Git inspection from the
  lists on this page. One file change, `sleep`, project build or unknown command
  refuses the whole line before any step starts. A sequence therefore never
  needs approval and also works in read-only and review mode.
* Each step is parsed, checked and sandboxed like a single command. The host
  carries piped bytes between the processes. No shell runs.
* `cd` takes one folder inside the workspace and applies to later steps. It
  cannot leave the workspace, follow a link or take part in a pipe.
* `&&` and `||` follow the exit code of the last command that ran. A pipe reports
  the exit code of its last command.
* The steps share one deadline and the 1 MiB output budget. A command that
  writes more than 1 MiB into a pipe refuses the line, because the next command
  would count or sort incomplete data. `yes | head` is one such case.
* Git can start a pipe but cannot read from one.
* Stop ends the running command and starts no other. Git is the exception: a Git
  step finishes or reaches the deadline first, as a single Git command does.
* `meta.steps` holds the number of steps. A saved deny rule that matches any step
  still refuses the line.

`sh()` in a script still takes one command.

### Local Git inspection

Select the checkout root in `cwd`. It must have a real `.git` directory.
Only local built-ins with specific option forms are available. Paths follow
`--` and are literal, relative to that checkout. A review or read-only call
can inspect Git without granting permission to run project code.

```json
{"command":"git status -sb","cwd":"service"}
{"command":"git diff --cached HEAD -- src"}
{"command":"git log -5 --oneline"}
{"command":"git show --stat HEAD~1 -- src"}
{"command":"git grep -n 'return 42' -- tests"}
```

Also supported are `git ls-files`, `git branch [--list|--show-current]`,
`git tag [--list]` and `git rev-parse [--short|--verify|--abbrev-ref] HEAD`.
History selectors accept `HEAD`, `HEAD^`, `HEAD~N` or a 7–40 digit hexadecimal
object ID. Patch and history commands force commit resolution. Log defaults to
50 entries and accepts counts through 1,000. Grep uses a fixed string.
`git_inspect.blood` defines the exact option set. There is no command for
staging, committing, fetching, checking out, configuring or deleting anything.

Git gets disposable SHA-1 metadata, including HEAD, the ordinary index,
supported refs, loose objects and packs. History, revision and branch queries
can omit the entire working tree. Commands such as status and unstaged diff
copy the visible tree. Supplying `-- src` limits that copy to the named
subtree and its ignore context, avoiding unrelated large build products. The copy omits local configuration, hooks, alternates, attributes,
reflogs and other helpers. Standard `.gitignore` files are copied for Git's
own untracked-file handling. Path restrictions exclude hidden and recognized
credential paths from listing, search and patches, including historical
patches. Commit messages, authors, branch names and ordinary file contents
remain visible. System and user Git config, optional index locks, replace
objects, credential helpers, pagers, external diffs, text conversion and
network protocols are disabled. Results can differ from a configured checkout.
Linked worktrees, submodule inspection, partial clones requiring fetches,
nonstandard object formats and external repositories are unsupported.

### Other project commands

Any other command, such as `npm test`, `pytest -q` or `./scripts/check.sh > log.txt`,
runs in a real shell after the person approves that exact text. A saved rule can refuse it but never approve it. Read-only and
review mode refuse it.

* **Files:** the command sees and changes the workspace itself, not a copy. It
  can read installed programs and system files. Its home and temporary folder
  are private and deleted at the end. Nothing else in the person's home is
  visible on Linux. On macOS reading it is refused, although a file's name and
  size stay visible.
* **Network:** none. Linux gives it an empty network of its own, where a test can
  start a server and call it. macOS refuses every connection, also to itself.
  Installing packages and `git push` therefore fail.
* **Git:** a command can read the repository. It cannot change `.git`.
  The next section covers `git add` and `git commit`. Git runs hooks and other programs named by its
  settings later, outside this sandbox. The hook folder, included settings files,
  separate Git folders and submodules inside the workspace therefore stay
  read-only too. When one of them is missing or a link, the command does not
  start and the reason says which. In a folder without a repository an
  empty, read-only `.git` stands there while a command runs, and disappears
  afterwards. Two things are not protected. One is a separate repository in a
  folder of the workspace that is not a submodule: do not run Git there after a
  command you do not trust. BloodyWerk does not add such a folder to the
  project. The other is an ordinary project file that a hook or a Git setting
  runs, such as `./tools/clean.sh` or a file in `node_modules`: a command can
  change it like any other file. In a folder without its
  own `.git` a command can also leave files that look like a bare repository.
  BloodyWerk's Git ignores them and no
  further command starts until they are gone. Your own Git does too with
  `git config --global safe.bareRepository explicit`. Git commands do not work
  in a linked worktree yet.
* **Leftovers:** everything the command started ends with it. On macOS a program
  written to escape can outlive it, still in this sandbox: without network and
  limited to the workspace.
* **Programs:** the host adds the person's own installations, such as nvm, Cargo
  or mise, read-only. A folder inside the workspace is never on the search path.
* **Limits:** the deadline and the 1 MiB output budget of every command apply.
  A script can start one with `sh()` after the same approval, and Stop ends it
  with everything it started.

### Commits

`git add` with plain paths, `-A` or `-u`, and `git commit -m "message"`, run after
the person approves the exact text. Both can be combined with the read-only
commands, as in `git add -A && git commit -m "Fix the total" && git status`.

* **What runs:** Git alone, without a shell, hooks, filters, signing or network.
  It writes only inside `.git`, and never its configuration, hooks or modules.
* **Author:** the name and address that Git has for the person here. Without
  them the command is refused.
* **What stays out:** a file that looks private, such as `.env`, new or already
  tracked, unless Git ignores it. The command is refused, and nothing is left out
  in silence. The person's own ignore file counts too.
* **Refused:** another repository inside the project, files that use a Git
  filter such as Git LFS, a project with changed submodules, a linked worktree, and a merge or rebase in progress.
  Amend, reset, branches and push stay with the person or with the app's Git page.

### Approved project builds and tests

The selected `cwd` is the whole project scope. Choose its smallest useful
root. An approved operation can execute code from anywhere in the copied
sources. Tests and compilers see a new snapshot on every call. They have no
access to the original checkout through these launchers. Outputs, compiled
programs, object files and caches are private to the call and discarded.

```json
{"command":"cc -std=c11 -Wall -Iinclude src/math.c tests/test.c --run","cwd":"calc"}
{"command":"c++ -std=c++17 -fsyntax-only src/main.cpp"}
{"command":"make test","timeout_ms":60000}
{"command":"python3 -m unittest discover -v","cwd":"tests"}
{"command":"blood test packages/core","timeout_ms":180000}
{"command":"blood run sample.main"}
```

* `cc`, `gcc`, `clang`, `c++`, `g++` and `clang++` compile C and C++ sources.
  On macOS these names select Apple Clang. The supported arguments include
  scoped `-I`, `-o`, `-c`, `-fsyntax-only`, language standards and a short
  list of optimization and warning switches in `development.blood`. Without
  an output name the result is `a.out` or a derived object name. The sandbox
  consumes `--run` and runs the newly linked program in a second, read-only
  sandbox with no arguments. Existing executables, binary inputs, response
  files, arbitrary linker options, plugins and external include roots are denied.
* `make`, `make all`, `make build`, `make check` and `make test` use installed
  GNU Make to expand dependencies and variables in a read-only dry run with
  subprocesses denied. Every line of the plan must parse before any recipe
  runs. At most 32 steps and 64 KiB of UTF-8 plan output are accepted.
  Supported steps compile, link objects built earlier in this request or run
  a freshly linked `./program` without arguments. Every step uses structured
  argv and a new sandbox. Shell recipes, recursive makes, installation,
  generated inputs, prebuilt objects and replacement of an earlier result
  are unsupported. A plan without compiler recipes is refused.
* `python3 -m unittest [discover] [-v]` discovers tests in the selected root
  with `-I -S -B` and no user site, site hooks or bytecode writes. The snapshot
  includes only visible Python source. Third-party environments, scripts
  passed on the command line and additional discovery roots are unsupported.
* `blood check`, `blood lint` and `blood test` accept an optional project target.
  Tests use the VM. `blood build` and `blood run` accept an optional entry
  name. Run builds to a private output and launches it under the smaller
  runtime profile. Commands use `--frozen`, a private DB and cache, the
  installed standard store and an offline, fixed local toolchain. Dependencies
  must be present within the copied source tree or available in the system
  toolchain. No package fetch, compiler download or home cache is available.

Project calls and Git add `meta.snapshot`, `phase`, `files` and `inputBytes`.
A successful direct compile or build with an artifact reports its size in
`artifactBytes`. A failed build or a truncated step stops the plan. The final
normal exit code is that of the last step. The wall deadline and 1 MiB capture
budget cover the whole operation. Snapshot timing is cooperative during file
I/O. A timeout, sandbox failure or unsafe plan returns a refusal.

### Project isolation and prerequisites

A fresh private directory under `/private/tmp` on macOS or `/tmp` on Linux
holds `work`, `out` and `tmp`. Inputs are copied with descriptor-relative,
no-follow checks. Selected inputs must be single-link regular files on the
same device. Limits are 50,000 examined entries, 8 MiB of path names,
32 MiB per selected file or final artifact and 128 MiB of copied inputs. The source snapshot omits
dot names, protected names and standard generated directories. C and C++
copy source and headers, Make also copies makefiles and `.mk` files, Python
copies `.py`, and Blood copies `.blood` and `package.lock`. The complete
extension list is in `snapshot.blood`. Git uses the separate selection above.
Ignore rules do not protect secrets. Cleanup is best effort on errors and
cannot run after a host crash or an external kill.

* macOS uses Apple Command Line Tools or the system Xcode installation, the
  macOS SDK and a deployment target of macOS 15. Seatbelt starts with deny
  default. Compilers can use their installed toolchain and private scratch.
  Only native builds can fork compiler and linker subprocesses. Blood builds
  can invoke the system ad hoc signer. No keychain, network, shell or desktop
  services are granted. Native tests have no write or fork grant. Python
  requires the developer installation's Python 3 framework.
* Linux targets ARM64 and x86-64 on the Debian/Ubuntu glibc multiarch layout,
  with `/usr/bin/bwrap`, unprivileged user namespaces, `--disable-userns` and
  seccomp support. The launcher drops
  capabilities, isolates network and PID namespaces, clears the environment,
  mounts installed runtime files and selected tools read-only and remounts
  the root read-only. The syscall filter blocks sockets, keyring access and
  process inspection. Tests and recipe expansion cannot fork processes.
  Compilers need the system headers and linker. Clang can be installed under
  `/usr/bin` or `/usr/lib/llvm-19/bin`. A no-exec temporary filesystem can
  prevent native test execution. No fallback weakens those restrictions.
* Blood commands require a trusted, root-owned release bundle at `/opt/blood`,
  `/usr/local/lib/blood` or `/usr/lib/blood` with an executable named `blood`
  and `std-store/sysroot.k2`. The path must have no symlink or group/world
  writable ancestors. Project-local and home installations are never selected.
  The host must trust the complete contents of installed runtime and tool
  directories. Hosts must keep all unrelated descriptors close-on-exec.
  A preflight refuses inheritable descriptors above stderr, but a concurrent
  opener could still race between the check and process creation.

## Upstream mapping and verification

| Werk source | Blood implementation |
| --- | --- |
| `packages/sandbox/src/{local-sandbox,env,seatbelt,bubblewrap,capped-buffer}.ts` | `paths.blood`, `files.blood`, `command.blood`, `snapshot.blood`, `launch.blood`, `linux_filter.blood` and `run_development.blood` |
| `packages/core/src/control/policy/{approval-policy,shell-scan,approval-flow}.ts` | `policy.blood`, `development.blood`, `git_inspect.blood`, `recipes.blood` and `execute.blood` implement decisions and enforcement. The host owns consent prompts and persistence. |
| `packages/core/src/control/capabilities/tools` | `tools.blood`, `files.blood`, `edits.blood`, `walk.blood`, `glob.blood`, `pattern.blood`, `match.blood`, `search.blood` and `script.blood` |
| `packages/core/src/execution/{sandbox,tool-output,jobs}.ts` | `command.blood` and `progress.blood` provide synchronous calls and command previews. `output.blood` saves non-script output in a host-provided directory. The host owns background jobs and directory cleanup. |

The local port deliberately has one selected root, bounded text and image reads, a
restricted command language and no elevation or unsandboxed execution.
Cloud providers, Windows isolation, PTYs, cancellation handles, persistent
rule storage, extra mounts and network-enabled modes are outside this
package. The separate script interpreter can call the host-only helpers.

From the workspace root with Blood 0.0.25 installed, run the package tests
and the workspace checks.

```sh
blood test packages/sandbox
blood test packages/sandbox --release --guard
blood check packages/sandbox
blood lint packages/sandbox
```

Tests use disposable temporary directories. They exercise actual utilities,
native builds, Make, unittest and a synthetic local Git checkout under the
available OS sandbox. The Git fixture constructs its own test objects and
index in Blood and needs no repository configuration or Git writes. Additional
tests check the launch profiles, Linux syscall decisions, permission policy,
outside-path denial, ignored credentials, capture limits and deadlines.

To exercise the repository's pinned Blood release in an isolated sample,
opt in to the slower test with a trusted absolute installation path. This
variable is read by the test alone. The public tool never consults it.

```sh
BW_TEST_BLOOD_ROOT="$PWD/.local/toolchain" BLOOD_OFFLINE=1 \
  .local/toolchain/blood test packages/sandbox/blood_tests.blood --timeout=480
```

A missing launcher or disabled Linux user namespaces should cause a refusal
even for an approved build. The kernel tests exercise that path and skip the
unsupported positive launches. Set `BW_TEST_REQUIRE_SANDBOX=1` on a capable
CI runner to require the real launcher. macOS Seatbelt was exercised with
both Command Line Tools and Xcode. An offline Ubuntu 24.04 ARM64 container
with Bubblewrap 0.9.0 exercised the refusal path under disabled user namespaces.
Successful Linux launches still require a Bubblewrap-capable host.

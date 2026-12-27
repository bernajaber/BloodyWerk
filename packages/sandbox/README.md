# sandbox

BloodyWerk uses this package for native model tool calls in one local workspace.
The host supplies the workspace, policy, review mode and approval decision.
Desktop file RPC, connector permissions, history, background jobs and the script
interpreter belong to their respective host packages.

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
| Read, list, search, inspection command | Allow | Allow | Allow | Allow |
| Write, edit, multi-edit, `touch`, `mkdir`, `sleep` | Deny | Ask | Allow | Allow |
| Single-file `rm`, `cp`, `mv` | Deny | Ask | Ask | Allow |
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

### Model tools

| Name | JSON arguments | Result details |
| --- | --- | --- |
| `read_file` | `path`, optional `offset` and `limit` | Numbered UTF-8 lines, one-based offset, default and maximum 2,000 lines. `meta` includes `total`, `finalNewline`, `lineClipped`, `truncated` and, for a nonempty page, `readRange.{path,startLine,endLine}`. |
| `list_files` | Optional `path`, `glob`, `offset`, `limit` | Recursive, sorted paths relative to the selected directory. Offset is zero-based. Default 500, maximum 2,000. `meta` reports `total`, `offset`, `shown` and `truncated`. |
| `search` | `pattern` and optional `path`, `glob`, `ignore_case`, `literal`, `files_only`, `context`, `max_results` | Search one file or a directory. Context clamps to 20. Default and maximum 2,000 matches. `meta.matches` contains workspace-relative `{path,line,text}` rows with one-based lines. `files_only` gives `meta.files` instead. `count`, `skipped`, `truncated` and `lineClipped` describe the result. |
| `write_file` | `path` and `content` | Create missing parent directories and create or replace a regular file. `meta.bytes` counts UTF-8 bytes. |
| `edit_file` | `path`, `old_string`, `new_string`, optional `replace_all` | Literal, non-overlapping replacements. The old string must be nonempty, different from the new string and unique unless replacing all. |
| `multi_edit` | `path` and `edits` | Apply 1–100 edit objects to one file in order. Each sees the prior edit. Publish only after all succeed. Both edit tools report `meta.edits` and `meta.replacements`. |
| `run_command` | `command`, optional `cwd`, `timeout_ms` and `description` | One noninteractive utility with combined stdout/stderr. `meta` includes `exitCode`, `elapsedMs`, `truncated` and `outputLimitReached`. A normal nonzero exit is a command result. |

The root is the default directory. File reads and edit results are capped at
4 MiB. Text must be valid UTF-8 without NULs. A full `write_file` may replace an
existing regular file without first decoding its previous contents. Read lines
clip at 2,000 bytes, keeping valid UTF-8 boundaries. Read and list pages reserve
39,872 bytes for their rows and give continuation offsets when needed. Limits
refer to decoded text before JSON escaping.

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
macOS or Linux filesystem. A filesystem root, a symlink in the workspace path
and an unsupported platform are refused. On macOS, the standard `/tmp/` and
`/var/` aliases expand to their fixed `/private` locations. Model paths can be
relative or absolute within the same root. They cannot contain parent
components, backslashes, control or directional formatting characters, `.git`
or private `.bw-sandbox-` staging names. The limits are 4,096 bytes, 64 path
components and 255 bytes per component.

File tools walk from directory descriptors one component at a time with
`O_NOFOLLOW`. They reject cross-device traversal, links (including hardlinked
files), directories as file operands, FIFOs and other special files. Directory
discovery skips links. Reads check identity and metadata before and after I/O.
Writing locks the containing directory without waiting, stages an exclusive
random sibling, checks for changes and publishes via rename or a no-clobber
link. A contended caller gets an error and can re-read before retrying. New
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
a shell. Expansion, pipelines, redirects, command substitution and background
execution are unavailable. Use `cwd` for a workspace subdirectory. File operands
must be relative to it and appear after options.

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
  deletion, command-supplied code, interpreters, Git, package managers, arbitrary
  project executables or build tools are enabled. OS utility mutations lack the
  atomicity of native file edits.

The executable always comes from a fixed absolute path in `/bin` or `/usr/bin`.
The host supplies null stdin and replaces the child environment with fixed
path, locale, timezone and dummy home values. Never pass credentials in command
arguments. Commands use a real operating-system sandbox with network disabled.

| Platform | Enforcement |
| --- | --- |
| macOS | `/usr/bin/sandbox-exec` applies a deny-default Seatbelt profile. It permits the selected executable, system runtime libraries, workspace reads and required system queries. Mutations permit writes to the named target and the source for `mv`. Host paths are separate profile parameters. |
| Linux | `/usr/bin/bwrap` needs working user namespaces and support for `--disable-userns`. Bubblewrap unshares namespaces, drops capabilities, mounts system runtime paths read-only and maps the project at `/workspace`. Only mutation commands receive a writable workspace bind. |

The host must trust the system launchers, utilities and runtime directories.
Before launch the package validates named operands using descriptors and
rechecks the root and working directory identities. OS launchers still consume
paths. A hostile process racing launch is outside this guarantee. The Linux
mutation mount covers the whole selected workspace, so its argv validation is
part of the boundary. Neither platform imposes an independent process memory or
disk quota. Keep unrelated host descriptors close-on-exec.

The default command timeout is 120,000 ms, configurable from 1 through 600,000.
Blood terminates the process group at the deadline or the 1 MiB combined
capture ceiling. The preview retains the beginning and end of captured output
when it exceeds 39,872 bytes. A missing or rejected launcher never triggers a
direct retry. The compatibility fields `outside_sandbox=false` and
`justification` grant no permissions. `outside_sandbox=true` always fails.

## Upstream mapping and verification

| Werk source | Blood implementation |
| --- | --- |
| `packages/sandbox/src/{local-sandbox,env,seatbelt,bubblewrap,capped-buffer}.ts` | `paths.blood`, `files.blood` and `command.blood` |
| `packages/core/src/control/policy/{approval-policy,shell-scan,approval-flow}.ts` | `policy.blood` and `execute.blood` implement decisions and enforcement. The host owns consent prompts and persistence. |
| `packages/core/src/control/capabilities/tools` | `tools.blood`, `files.blood`, `edits.blood`, `walk.blood`, `glob.blood`, `pattern.blood`, `match.blood`, `search.blood` and `script.blood` |
| `packages/core/src/execution/{sandbox,tool-output,jobs}.ts` | Bounded synchronous calls, paginated reads and command previews. The package keeps no background job registry or spill directory. |

The local port deliberately has one selected root, UTF-8 text reads, a
restricted command language and no elevation or unsandboxed execution.
Images, cloud providers, Windows isolation, PTYs, cancellation handles, saved
permission rules, extra mounts and network-enabled modes are outside this
package. The separate script interpreter can call the host-only helpers.

From the workspace root with Blood 0.0.25 installed, run the package tests
and the workspace checks.

```sh
blood test packages/sandbox
blood test packages/sandbox --release --guard
blood check
blood lint
```

Tests use disposable temporary directories. They exercise actual utilities
and kernel isolation where available, including independent denial of sibling
reads and read-only writes. If the launcher is missing or Linux disallows user
namespaces, the command tests verify fail-closed behavior with a disposable
target. The development environment exercised macOS Seatbelt directly.
Linux runtime behavior still needs verification on a Bubblewrap-capable host.

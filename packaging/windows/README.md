# BloodyWerk for Windows x86-64

This experimental native build targets 64-bit Windows 10 and 11 on Intel or AMD.
The desktop uses Blood UI with Direct3D 12 and DirectWrite. Keep the three
executables together. The desktop starts its sibling `werk.exe` for local
requests. The separate web client only starts when you launch it.

This build does not yet include the drawing libraries and the font that agent
pages use (Mermaid, ELK and Inter). Pages keep their text and layout, but a
page exported to one file has no diagram library and uses the system font.
macOS and Linux packages include them.

## Run the portable ZIP

The executables use the Microsoft Visual C++ x64 runtime. If Windows reports
a missing `VCRUNTIME140.dll`, install the current
[Microsoft Visual C++ Redistributable for x64](https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist).
The runtime is separate from the ZIP.

Obtain the ZIP and its checksum from a trusted release. In PowerShell, from the
directory containing both files, run the following commands.

```powershell
$name = 'BloodyWerk-windows-x86_64'
$expected = ((Get-Content "$name.zip.sha256" -Raw) -split '\s+')[0]
if ((Get-FileHash "$name.zip" -Algorithm SHA256).Hash -ne $expected) { throw 'Checksum mismatch' }
Expand-Archive -LiteralPath "$name.zip" -DestinationPath .
& ".\$name\bin\werk.exe" rpc methods
& ".\$name\bin\BloodyWerk.exe"
```

Open a folder on a local NTFS drive, or pass `--project 'C:\Work\Example'`.
If the graphics driver is unavailable, set `$env:BLOOD_UI_FORCE_WARP = '1'`
for software rendering. The archive is unsigned. It installs no services
and makes no permanent PATH changes.

## Supported scope

- Use the CLI and desktop for local projects and conversations, streamed
  model replies, questions and cancellation, settings, tasks, scratchpads,
  file browsing and code search. The CLI exposes its Windows RPC list with
  `werk.exe rpc methods`. Use forward slashes for paths inside a checkout.
- Save ordinary UTF-8 text files on local NTFS using the editor or the
  `saveFile` RPC. The CLI also supports `createEntry`, `saveFileAsset`,
  filename indexing, change polling and the find bar. Agent edits use the
  same replacement mechanism and respect the selected approval policy.
  Read-only and review modes block writes even after approval.
- The CLI supports thread comments, project artifact and edit history,
  attachment text and image reads, and staged HTML, PDF and media previews.
  `readPreview` returns bytes and headers. A viewer must preserve the
  sandbox policy and call `clearPendingPreviews` on teardown. This archive
  includes no embedded browser or system thumbnail generator.
- Existing files must have ordinary attributes, a single link and data
  stream, and the same owner, group and access permissions as a new file in
  the same folder. A failed check leaves the file untouched. File saves
  require NTFS support for handle-relative replacement on Windows 10 1709
  or newer. Use an external editor for files with special metadata.
- Git state, diffs, staging, commits, branches and worktrees work when
  [Git for Windows](https://gitforwindows.org) is in a folder of `PATH` or
  in a standard install folder. The preview never runs a `git.exe` from a
  checkout. The desktop shows them in **Changes**, **Worktrees** and
  **Manage worktrees**. Cloud worktrees stay hidden.
- Themes, icon packs, key bindings, mods, import and export, code review,
  pull requests and Linear tickets work as on the other systems. GitHub needs
  the GitHub CLI, signed in.
- Rename, deletion, shell commands, terminal tabs, port management, local MCP
  command transports, and Unix platform helpers are
  unavailable.
  Approval cannot enable an unsupported command.
- Use local drive paths and ordinary filenames. UNC and device paths, NTFS
  alternate streams, ambiguous DOS names, and workspace traversal through
  junctions are unsupported. Avoid tilde aliases in workspace file requests.
  Keep the profile under a private Windows account directory. Its default
  is `%USERPROFILE%\.bloodywerk`. A custom `BLOODYWERK_HOME` must be a
  private local directory with suitable inherited NTFS permissions.
- Provider API keys are saved in `settings\auth.json` in the profile, in clear
  text as in Werk. Add a provider in the app, use a local model endpoint, or
  give the process the documented environment variable of the provider. MCP
  secrets, account sign-in and subscription sign-in are unavailable. Do not put
  credentials in arguments, in other files or in a shared profile. HTTP uses the system
  `C:\Windows\System32\curl.exe` with an isolated environment and OS TLS
  verification. This preview requires a standard `C:\Windows` installation.
- `werk.exe --server` accepts `BLOODYWERK_TOKEN` for an existing API service.
  `bloodywerk-web.exe` is the browser client for an existing BloodyWerk API
  server. Supply `BLOODYWERK_WEB_ENDPOINT`, `BLOODYWERK_WEB_TOKEN` and a
  distinct random `BLOODYWERK_WEB_ACCESS_KEY` through a trusted process
  environment. Open the printed loopback URL and sign in with the web access
  key. Stop with Ctrl+C. Keep it on a trusted single-user computer. The
  Windows clients refuse Unix secret-file options. The API server requires
  Unix permission checks and is excluded from this archive.

## Build from source

Use a short checkout path, LF line endings (`core.autocrlf=false`,
`core.eol=lf`, `core.symlinks=false`), x64 PowerShell 7.4 or newer, Git,
LLVM with `clang.exe` and `lld-link.exe` (19 or newer recommended), Visual
Studio Build Tools with the Desktop development with C++ workload, and a
Windows 10 or 11 SDK. Use an x64 developer shell or let the build locate
Visual Studio through `vswhere.exe`. Run from the repository root.

```powershell
pwsh -NoProfile -File ./scripts/windows/ci.ps1
```

The command installs the pinned official Blood 0.0.25 Windows x86-64 release
in `.local/windows-blood-0.0.25`, restores the standard-library proof
timestamps, fetches the locked dependencies and checks the selected native
entry points. It runs Blood protocol, NTFS, sandbox and web tests, builds the
release executables and a separate integration verifier, and checks AMD64
PE32+ headers. It extracts a fresh copy of the ZIP and verifies every file.
The smoke run uses a temporary profile and checkout with spaces and Unicode,
a loopback web listener, a loopback model fixture, and the native window
backend with WARP. Any failed check stops packaging before publication.
Outputs are `dist/BloodyWerk-windows-x86_64.zip` and its `.sha256` file.
The job covers the Windows subset. Unix-only fixtures run on their own hosts.

The desktop and verifier use Blood’s Windows `--emit ir` bootstrap because
the 0.0.25 external-package scanner rejects assembly annotations in
preprocessed SDK headers. The build verifies Blood’s generated bootstrap
script and the staged UI files against pinned SHA-256 digests. It adds the
SDK libraries listed by Blood’s UI packages to the generated link command.
Neither the installed compiler nor its package cache is modified.

For iteration, `./scripts/windows/build.ps1 -Target cli -Dev` builds just
the CLI. `-Target desktop` also builds its CLI worker. `-Target web` builds
the web client. The default builds all three under `build/windows/bin`.
`./scripts/windows/package.ps1` builds and checks the portable archive
without the extra regression suite. Use `-FromBuild` to package existing
executables. `./scripts/windows/smoke.ps1` exercises the build directory.
The installer can use a local copy of the official release via
`./scripts/windows/bootstrap.ps1 -ArchivePath 'C:\Downloads\blood-0.0.25-windows-x86_64.zip'`.
After dependencies have been fetched, `-Offline` on the build, package or
CI script suppresses downloads. A digest mismatch stops installation.
Inspect a damaged toolchain and move it aside before retrying.

## Linux features through WSL2

WSL2 with Ubuntu 24.04 and WSLg is a separate Linux build. It can be useful
when you need the Linux terminal helper or the API server. Keep the source,
profile and checkout in the distribution's Linux filesystem under `$HOME`
so Unix file modes work. From a Linux checkout, follow `packaging/linux/README.md`
and run `sudo ./scripts/linux/install-deps.sh` followed by
`./scripts/linux/package.sh`. The Linux desktop requires WSLg, fonts and a
working Vulkan driver. Some WSL configurations restrict user namespaces
used by the command sandbox. Leave the sandbox enabled.

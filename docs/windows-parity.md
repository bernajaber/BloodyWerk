# Paired checks on Windows x64

Run this job on a trusted, clean revision in a disposable Windows x64 runner. It compares selected Werk tests with their mapped Blood tests. The [native UI evidence](ui-evidence.md#run-on-windows-x64) has its own CI gate and contributes no paired results.

## Run the comparison

Use the [Windows build prerequisites](../packaging/windows/README.md#build-from-source), including LF line endings and PowerShell 7.4 or newer. Install the official x64 Node **v24.22.3** on PATH. Use an elevated runner with Windows Defender Firewall enabled and permission to add temporary rules. Leave `build/parity/windows` absent at startup to prevent stale artifacts. From the repository root run

~~~powershell
pwsh -NoProfile -File ./scripts/windows/parity.ps1
~~~

In GitHub Actions, restrict the entire comparison step to trusted pushes or an explicit dispatch on a reviewed revision. Never run it on a pull request, including through `pull_request_target`. Check out that exact SHA with credential persistence disabled. The launcher also rejects pull request refs, other event types, dirty checkouts and a mismatch with `GITHUB_SHA`. A script in an untrusted checkout cannot enforce the workflow's trust boundary.

Setup needs access to the official Blood distribution and locked packages, the pinned public Werk Git objects and the npm registry. The launcher fetches only the SHA in [werk.rev](../upstream/werk.rev) into a fresh bare repository. PairWerk checks the commit and tree and emits literal Git archive paths. The ZIP includes the root manifests, the complete shared packages in `WINDOWS_TREES`, and the desktop test files, local modules and manifests listed by the [Windows selection](../tools/pairwerk/windows_files.blood). PairWerk verifies the extracted Git blob IDs before installation and again before comparison. The launcher verifies the SHA-512 of the Windows pnpm **12.4.2** archive against the digest pinned from Werk's lockfile. It installs the dependencies of the host package and the workspace packages it uses, including development dependencies, with `--frozen-lockfile` and `--ignore-scripts`.

## What runs

The current selection has **1390 scenarios in 197 Werk files**. These counts describe the plan. Measurements require a Windows verdict and fresh reference observations.

| Upstream area | Cases | Checks |
| --- | ---: | --- |
| Protocol | 79 | Schemas, wire messages, in-memory ports and mock HTTP responses |
| Desktop | 142 | Git controls, diff scheduling, guide ordering, navigation, pane layout, tab marks, drafts, quick open, approvals, transcript state and model lists |
| Host | 34 | Git parsing, thread placement, attention, event projection, simulated prompt suggestions, project membership and GitHub write policy |
| Telemetry | 6 | Scrubbing synthetic strings and properties |
| Shared packages | 1129 | The exact cases in [parity/windows.tsv](../parity/windows.tsv), from 154 files of the core, MCP, host and telemetry tests |

Each row of `parity/windows.tsv` names a Werk test file, its Blood test file and exact Werk lines. Add a case only after it ran and passed on both sides on Windows. A few Werk tests need an earlier test of the same file, so list those together. PairWerk refuses a case without a reviewed pair, a changed Blood file, a stale line, and a Blood test whose own body can return or skip early because of the system. It does not follow helper functions, so check those by hand. These tests use files in their own temporary profile and servers on loopback. Cases that need a child process, a worker, a symbolic link or PostgreSQL cannot run under the permission model and stay out.

The desktop modules and the hand-reviewed host and telemetry modules import only Node built-ins at runtime. The diff scheduler uses fake time and geometry. Prompt suggestions use manually completed promises. The selection leaves out the persistent workspace case at `event-compaction.test.ts` line 137, the timing benchmark at `scrub.test.ts` line 24 and the real timeout at `prompt-suggestions.test.ts` line 110. It never runs Git commands, providers or the desktop application as part of these cases. Four partial mappings retain their original scope.

* `pairwerk.windows.main` exposes `archive-windows SCRATCH`, `plan-windows SCRATCH` and `compare-windows REVISION SCRATCH`. Each starts with the mappings in [parity/pairs](../parity/pairs/) and reviewed blobs in [reference.tsv](../parity/reference.tsv). It accepts the reviewed `packages/protocol/test/` subset and additional exact file, line and native file registrations at this pin. The [exclusion registry](../parity/exclusions.tsv) removes individual Windows or all-platform cases from both test selectors. An excluded case stays pending even when its siblings pass.
* Setup, native tests and each reference file use separate temporary homes and temporary directories. The launcher supplies explicit environment entries and argument arrays. No inherited provider settings, credentials, proxies or Node options reach the tests. Blood runs the exact files and names with `--frozen --json test --engine native --exact` and `BLOOD_NO_VERDICT_CACHE=1`. The native verdict must cover exactly those names on Windows x64. PairWerk rejects oversized invocations before launching tests.
* Each reviewed file runs once using Node's built-in TypeScript transformation, the exact test-name pattern and `--test-isolation=none`. Node's permission model allows reads inside the extracted reference, reads and writes inside the temporary profile of that one file, and no workers, add-ons or child processes. A small hook resolves Werk's extensionless TypeScript imports, which its own runner resolves in a worker. The permission model disables `fsync`, so the hook checks the file handle and skips only the flush. The host package's own loader supplies its `?raw` imports. Node 24 does not enforce a network permission, so the launcher blocks inbound and outbound traffic for a private copy of Node with Windows Firewall. It removes those rules in a `finally` block. It never changes firewall profile settings or the installed Node binary.
* The Windows entry reads fresh TAP directly and never opens a reference cache. Each evidence record includes the Windows build, hashes of Node and the firewall service, the launcher and source fingerprints, the exact selection digest and `reference_cached: false`. PairWerk checks the TAP hierarchy, exact set of titles and process exits against individual uncached native observations. Failed, skipped, absent, extra or malformed reference results cannot establish equivalence.
* The [reporter](../tools/parityreport/README.md) uses `--platform windows` and the shared [baseline](../parity/baseline.tsv). An observed native failure against a passing reference is divergent and fails CI. An inconsistent process exit or incomplete native selection invalidates the run. All unmeasured scenarios remain pending. A mapped invocation can give a contract partial coverage only.

### Native test workspace

Blood 0.0.25 normally compiles the renderer's C sources for any native test whose package grants UI FFI, even a pure reducer test. Its external C checks reject inline assembly in the Windows Clang headers. The desktop application and WARP verifier use the checked desktop bootstrap. The test runner has no equivalent bootstrap option.

The launcher extracts `workspace.blood`, `package.lock`, `apps`, `packages` and `tools` from the reviewed implementation commit into `SCRATCH/implementation`. During planning, [PairWerk](../tools/pairwerk/windows_profile.blood) moves the existing UI dependency declarations in the desktop and prose manifests into a private workspace member. Its only source declares an empty namespace. Desktop and prose can use the locked UI types through that member without granting it FFI. Review tests inherit this restriction through prose. No renderer replacements or test stubs are linked. A case that requires the native renderer fails the build.

The original checkout, frozen lock, source definitions and test bodies stay unchanged. PairWerk checks the workspace, lock and selected test bytes against the checkout and verifies the four profile files before accepting the receipt. The profile digest contributes to the runner fingerprint. On incomplete native selections, the launcher reports counts and recognized compiler failure categories. It discards raw refusal text with the private workspace.

Before widening the selection, review the entire reference file, its runtime imports and the exact native test bodies. Node loads the file even when a name pattern filters out some tests. Keep cases that rely on other loaders, native add-ons, real services, subprocesses or platform-specific early returns out of this run. A new upstream commit requires a fresh review of the Windows pin.

The native selection is split into runs of at most 24,000 bytes for file names, selectors, quoting and separators. The remainder of the Windows command line is reserved for the executable and fixed flags. Every run has its own exact verdict, and PairWerk joins them only when the compiler and the source state are the same. Removing selectors or using a whole directory can silently execute unrelated siblings.

## Collect the result

Gate CI on the command exit code. Collect only `build/parity/windows/` for this job. It contains `index.html`, `report.json`, `results.tsv`, `equivalent.tsv` and the sanitized per-scenario and contract JSON in `evidence/`. A rendered report can document an incomplete comparison or baseline loss and still fail CI. A setup or invalid-input failure can stop before a report exists. Never promote the candidate baseline automatically or upload raw TAP, compiler verdicts, the reference, package stores or temporary profiles. Collect `build/ui-evidence/` separately on success and failure of the Windows desktop job.

For the combined dashboard, restore the Windows artifact under `build/parity/windows/` before running `build/pairwerk combine build/parity macos linux windows` on the reporting host. Uploading a single directory in GitHub Actions puts its contents at the artifact root. Download that artifact separately from the merged Unix results to preserve the platform directory.

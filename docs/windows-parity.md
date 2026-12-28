# Paired protocol checks on Windows x64

Run this job on a trusted, clean revision in a disposable Windows x64 runner. It compares the reviewed Werk protocol tests with their mapped Blood tests. The [native UI evidence](ui-evidence.md#run-on-windows-x64) has its own CI gate and contributes no protocol results.

## Run the comparison

Use the [Windows build prerequisites](../packaging/windows/README.md#build-from-source), including LF line endings and PowerShell 7.4 or newer. Install the official x64 Node **v24.22.3** on PATH. Use an elevated runner with Windows Defender Firewall enabled and permission to add temporary rules. Leave `build/parity/windows` absent at startup to prevent stale artifacts. From the repository root run

~~~powershell
pwsh -NoProfile -File ./scripts/windows/parity.ps1
~~~

In GitHub Actions, restrict the entire comparison step to trusted pushes or an explicit dispatch on a reviewed revision. Never run it on a pull request, including through `pull_request_target`. Check out that exact SHA with credential persistence disabled. The launcher also rejects pull request refs, other event types, dirty checkouts and a mismatch with `GITHUB_SHA`. A script in an untrusted checkout cannot enforce the workflow's trust boundary.

Setup needs access to the official Blood distribution and locked packages, the pinned public Werk Git objects and the npm registry. The launcher fetches only the SHA in [werk.rev](../upstream/werk.rev) into a fresh bare repository. It archives the protocol and config packages and the root manifests without checking out a branch. PairWerk checks the commit, tree and extracted Git blob IDs before installation and again before comparison. The launcher verifies the SHA-512 of the Windows pnpm **12.4.2** archive against the digest pinned from Werk's lockfile. It installs production dependencies with the protocol filter, `--frozen-lockfile` and `--ignore-scripts`.

## What runs

* `pairwerk.windows.main` exposes `plan-windows SCRATCH` and `compare-windows REVISION SCRATCH`. Both select the intersection of the mappings in [parity/pairs](../parity/pairs/), reviewed blobs in [reference.tsv](../parity/reference.tsv) and paths under `packages/protocol/test/`. The checked-in pin currently has 79 mapped scenarios in 15 files. Changes to that set require reviewing the tests and their imports for local-only behavior.
* Setup, native tests and each reference file use separate temporary homes and temporary directories. The launcher supplies explicit environment entries and argument arrays. No inherited provider settings, credentials, proxies or Node options reach the tests. Blood runs the exact names with `--frozen --json test --engine native --exact` and `BLOOD_NO_VERDICT_CACHE=1`. The native verdict must cover the selected names on Windows x64.
* Each reviewed file runs once using Node's built-in TypeScript transformation, the exact test-name pattern and `--test-isolation=none`. The tests use in-memory message ports and mock HTTP responses. Node's permission model allows reads inside the extracted reference and grants no writes, workers, add-ons or child processes. Node 24 does not enforce a network permission, so the launcher blocks inbound and outbound traffic for a private copy of Node with Windows Firewall. It removes those rules in a `finally` block. It never changes firewall profile settings or the installed Node binary.
* The Windows entry reads fresh TAP directly and never opens a reference cache. Each evidence record includes the Windows build, hashes of Node and the firewall service, the launcher and source fingerprints, the exact selection digest and `reference_cached: false`. PairWerk checks the TAP hierarchy, exact set of titles and process exits against individual uncached native observations. Failed, skipped, absent, extra or malformed reference results cannot establish equivalence.
* The [reporter](../tools/parityreport/README.md) uses `--platform windows` and the shared [baseline](../parity/baseline.tsv). An observed native failure against a passing reference is divergent and fails CI. An inconsistent process exit or incomplete native selection invalidates the run. All unmeasured scenarios remain pending. A mapped invocation can give a contract partial coverage only.

## Collect the result

Gate CI on the command exit code. Collect only `build/parity/windows/` for this job. It contains `index.html`, `report.json`, `results.tsv`, `equivalent.tsv` and the sanitized per-scenario and contract JSON in `evidence/`. A rendered report can document an incomplete comparison or baseline loss and still fail CI. A setup or invalid-input failure can stop before a report exists. Never promote the candidate baseline automatically or upload raw TAP, compiler verdicts, the reference, package stores or temporary profiles. Collect `build/ui-evidence/` separately on success and failure of the Windows desktop job.

For the combined dashboard, restore the Windows artifact under `build/parity/windows/` before running `build/pairwerk combine build/parity macos linux windows` on the reporting host. Uploading a single directory in GitHub Actions puts its contents at the artifact root. Download that artifact separately from the merged Unix results to preserve the platform directory.

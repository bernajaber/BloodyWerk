# Offline release review

`releasecheck` is a Blood port of the version, preflight, updater metadata and release planning helpers at [the pinned Werk revision](../../upstream/werk.rev). It can review a proposal, explain a skipped build, validate captured CI evidence or show what a release would change in a disposable checkout.

**Nothing here builds, signs, publishes or deploys a release.** The executable has no network capability. It reads the specified checkout or files, accepts JSON on stdin and returns a preview on stdout. It never writes a file, updates a ref, runs a workflow or reads signing credentials. The operation names `publish` and `recover` and the `autopublish` flag describe decisions from the original planner. They authorize no action. The separate [`releasewerk`](../releasewerk/README.md) tool has the commands that publish. Captures are untrusted review data. A matching plan digest checks consistency and supplies no proof of origin.

## Build and exercise

From the repository root with Blood 0.0.25 and the locked packages available, use a private directory.

```sh
set -eu
umask 077
work=$(mktemp -d)
queue="$PWD/scripts/build-queue.sh"
blood="$PWD/.local/toolchain/blood"
"$queue" "$blood" --frozen check releasecheck
"$queue" "$blood" --frozen lint releasecheck
BLOOD_NO_VERDICT_CACHE=1 "$queue" "$blood" --frozen test releasecheck
"$queue" "$blood" --frozen build releasecheck.main -o "$work/releasecheck"
"$work/releasecheck" version 1.2.9
"$work/releasecheck" version 1.2.9 minor
"$work/releasecheck" audit tools/releasecheck/fixtures/release-policy.txt
```

Git must be installed for the history and proposal checks. Use a trusted, private, disposable copy of a complete repository with a local main tracking ref and release tags. The Git subprocess has a fixed environment, no inherited user configuration, disabled hooks, disabled lazy fetching and no allowed transport protocols. A missing object fails the check. Tests create separate temporary repositories with synthetic commits and local tracking refs. A test can apply the proposed bytes only inside its own fixture.

## Catalog and preflight

`version CURRENT [BUMP]` resolves `patch`, `minor`, `major` or an explicit stable version. The simple version command allows equality. `next CURRENT [BUMP]` must advance beyond both the checkout version and the last published version and respect reservations in drafts and tags.

```sh
"$work/releasecheck" next 0.1.92 <<'JSON'
{
  "responses": {
    "n8n-io/werk": {"status":200,"body":{"permissions":{"push":true}}},
    "n8n-io/werk/releases?per_page=100&page=1": {"status":200,"body":[{"tag_name":"v0.1.93"}]},
    "n8n-io/werk/tags?per_page=100&page=1": {"status":200,"body":[]}
  }
}
JSON
```

The output is `0.1.94`. The `responses` keys are the exact paths after `/repos/`. Supply the JSON value as `body`, including arrays. A page of 100 entries requires a second response. Missing responses, invalid records and HTTP errors stop the review. Before the first stable Werk release, supply both catalog pages for `n8n-io/werk-releases` too. Local preparation requires Boolean `permissions.push` before reading drafts. An Actions plan instead requires a separate string-valued `DRAFT_TAGS` containing a JSON array of tag strings.

`preflight` takes a simulated `env` object. Pass only presence flags. The tool does not read your environment for these values. A missing flag produces an error listing the selected prerequisites. Values must be strings.

```sh
"$work/releasecheck" preflight <<'JSON'
{"env":{"TARGET":"cloud","HAS_GCP_WORKLOAD_IDENTITY_PROVIDER":"true","HAS_GCP_RELEASE_SERVICE_ACCOUNT":"true"}}
JSON
```

Choose `desktop` (alias `mac`), `cloud` or `all`. Desktop flags use `HAS_` with `MAC_CERTIFICATE_P12_BASE64`, `MAC_CERTIFICATE_PASSWORD`, `APPLE_ID`, `APPLE_APP_SPECIFIC_PASSWORD` and `APPLE_TEAM_ID`. For a simulated Actions run, also include the first-attempt main dispatch fields below and a matching captured main tip or release proposal. The optional `manifest` string is the exact local text. When it is absent, the captured manifest history must be empty.

## Proposals and plans

| Command | Input and result |
| --- | --- |
| `prepare DIR` | Supply `responses`, `notes` and optional `bump` and `target`. The result includes a summary and three suggested edits with relative paths and contents. Set `preview_only` to Boolean true to inspect a proposal without checking the tracking ref or dirty files. |
| `range DIR BASE [PROPOSAL_HEAD]` | Compare HEAD with a full 40-hex base commit. The optional source head checks first-parent history independently of a synthetic merge. A split proposal fails even when the combined diff looks valid. |
| `plan DIR` | Supply `env`, `responses` and, for recovery or promotion, the original `artifact` string. The result contains `output` and, for a new build decision, a serialized plan in `artifact`. |
| `read-plan` | Supply the exact `artifact` and an `env` with `PLAN_HASH`, `SOURCE`, `BUILD_RUN`, `CI_RUN`, `VERSION` and `TARGET`. The command validates these against the plan before returning its release record. |
| `stamp DIR` | Supply `env` with `GITHUB_ACTIONS` set to the string true, the main repository, ref and first attempt, `SOURCE` and `VERSION`. Prints the proposed package JSON after checking the source, package and version floor. |
| `metadata VERSION MANIFEST ZIP DMG` | Read the three files and print the proposed updater YAML. Check the version, URLs, ZIP size, both ZIP digests and legacy path before replacing only the final DMG size and SHA-512. |
| `audit WORKFLOW` | Inspect an inert local copy of Werk's release workflow. Check dispatch, permissions and dependency conditions. Return the file's Git blob ID, a policy digest and the selected fields. No command or condition is executed. |

For a manual plan, these are the fields of `env`. Use actual local commit IDs from the disposable checkout. Add the synthetic response map to the same input document.

```json
{
  "env": {
    "GITHUB_REPOSITORY": "n8n-io/werk",
    "GITHUB_REF": "refs/heads/main",
    "GITHUB_RUN_ATTEMPT": "1",
    "GITHUB_RUN_ID": "7",
    "GITHUB_SHA": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "GITHUB_EVENT_NAME": "workflow_dispatch",
    "OPERATION": "release",
    "DRAFT_TAGS": "[]"
  }
}
```

Use `release` for an automatic patch, `prepared` for the latest reviewed three-file proposal, or `cloud` and `rehearse` for checks without a new artifact. To model a scheduled decision set `GITHUB_EVENT_NAME` to `schedule` and `NIGHTLY_ENABLED` to the string true. `COMBINED_ENABLED` opts in to server changes and combined promotion. Recovery and promotion need the original `BUILD_RUN` and a fresh dispatch ID. They recheck the saved source, current head, ancestry, unchanged proposal and original CI run. The verifier checks one captured snapshot and reports unfinished runs immediately.

The following paths belong under `n8n-io/werk/`. The [test fixtures](fixture_tests.blood) show complete offline records, including exact job names and the two supported CI layouts.

| Captured path | Expected body |
| --- | --- |
| `git/ref/heads/main` | `object.sha` of the current main tip |
| `actions/workflows/ci.yml/runs?branch=main&event=push&head_sha=SHA&per_page=1` | `workflow_runs` with a completed successful main push from the correct repository |
| `actions/runs/ID/jobs?filter=latest&per_page=100&page=1` | `jobs` with exactly one success per required name |
| `actions/workflows/ci.yml/runs?branch=main&event=push&status=success&per_page=100&page=1` | `workflow_runs` for selecting a green first-parent ancestor, at most ten pages |
| `actions/runs/ID` | The original completed release workflow run, first attempt |
| `contents/apps/desktop/release.json?ref=main` | `encoding` set to `base64` and the encoded `content` for preflight |
| `commits?sha=main&path=apps/desktop/release.json&per_page=1` | An empty array if there is no local proposal |

## Boundaries and original dependencies

Inputs on stdin and Git output are bounded at 16 MiB. Updater and workflow documents are bounded at 1 MiB. The updater reader supports the block style used by Electron Builder, including reordered ZIP and DMG entries, quoted strings, comments and CRLF. It rejects aliases, flow mappings, complex escaping and unsupported indentation. It hashes regular files in 256 KiB chunks. It does not run `codesign`, `plutil` or notarization tools.

The workflow audit reads selected block mappings and folded expressions in the pinned layout. Its policy checks follow the original string assertions. Other YAML layouts and expression evaluation are outside its scope. The [text fixture](fixtures/release-policy.txt) is an unmodified copy of the public `.github/workflows/release.yml` from [the pinned source](../../upstream/werk.rev). It contains no secret values. The tests parse it as data and modify copies in memory to check rejection paths. No active workflow, release builder or hosted runner is exercised.

The [pair ledger](../../parity/pairs/releasecheck.tsv) records the assertions reviewed against the four upstream files. A mapping does not count as execution evidence. The original version and preflight files use Node built-ins. Versioning injects mock responses. Preflight spawns the Node executable with artificial flags and rejects reruns before lookup. The metadata and plan files also import `yaml` 2.9.1 from the root package. The latter requires a local Git executable, temporary repositories, a private plan file and the original workflow resource. None of those tests requires live release credentials or network access.

The two workflow checks read all 392 lines of the fixture. They restore repository line endings on CRLF checkouts, require the Git blob `7835e495e35d824d61d5a7c7dccea7621fd8d69b` to match [the source inventory](../../upstream/files.tsv) and check the SHA-256 of the policy fields. Run the tests from the repository root. When the pin changes, compare the original file, review the relevant conditions, then update the snapshot and digests together.

Derived from n8n Werk under [Apache 2.0](../../LICENSE). See [NOTICE](../../NOTICE).

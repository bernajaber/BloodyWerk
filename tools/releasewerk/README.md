# Release commands

`releasewerk` is a Blood port of the scripts that publish a release at [the pinned Werk revision](../../upstream/werk.rev). It selects a release, deploys the cloud server, and stages, publishes and verifies a GitHub release.

**These commands can change public data.** [`releasecheck`](../releasecheck/README.md) is the offline review tool. It has no network capability and it never writes a file or starts a workflow. To keep that rule, the commands with effects are in this separate tool. This tool uses the version, plan and updater rules of `releasecheck` and has no second copy of them.

The release identity is that of Werk, as in `releasecheck`: the repository `n8n-io/werk`, the old feed `n8n-io/werk-releases` and the `n8n-Werk` file names. BloodyWerk does not use this tool for its own packages.

## Commands

Run each command in the root of a Werk checkout.

| Command | Original script | Effect |
| --- | --- | --- |
| `release` | `release.mjs` | `--now` or `--cloud-only` starts the release workflow on `main`. Without them, writes the three files of a reviewed proposal. `--dry-run` only shows the result. |
| `cloud` | `release-cloud.mjs`, `release-cloud-run.mjs` | Checks docker and gcloud. Deploys the tested commit to Cloud Run by digest. `--dry-run` stops after the checks. |
| `mac VERSION` | `release-mac.mjs` | Checks the planned version and the notary profile. |
| `feed FILE` | `release-assets.mjs` | Checks that a packaged app updates from the public repository without a token. |
| `assets` | `release-assets.mjs` | Checks the staged files and the three updater feeds. For the `build` operation, writes `release-evidence.json`. |
| `publish` | `release-publish.mjs` | Creates a draft, uploads files, or publishes an approved draft. |
| `delivery [--bridge]` | `release-delivery.mjs` | Downloads the public release and compares each file with its receipt. |

`assets`, `publish` and `delivery` read the same environment variables as the original scripts. `publish` accepts only a first attempt on `main` in the Werk repository.

## Boundaries

- All HTTPS requests go through the `Web` service. The native layer runs the system curl and sends the token on a private pipe. The token is never an argument, and it goes only to `api.github.com` and `uploads.github.com`.
- Downloads go to a private folder that the tool removes at the end.
- A draft continues only if its receipt matches the build run, the notes and the digest of each file. Only `recover` can remove an empty file that a failed upload left.
- `gh`, `docker`, `gcloud`, `git` and `xcrun` go through the `Commands` service, without a shell. An argument error comes before the first command.
- The Cloud Run retry uses an existing revision only if its image and digest match the tested commit. It writes the output for the promotion only after all checks pass.
- The tool uploads and downloads one file at a time. The original scripts process four files at a time.

## Parts that are not ported

- The GKE rollout and its infrastructure pull request. `cloud --target=gke` accepts only `--dry-run`.
- The signed Electron build, its packaging and the source map upload of `release-mac.mjs`. `mac` stops after the checks. It uses only a keychain profile, because the original gives the Apple password to `xcrun` as an argument.

## Tests

The tests replace `Web` with a GitHub in memory and `Commands` with a Cloud Run project in memory. The argument tests run the native command layer with small scripts in a temporary folder. No test contacts a service.

```sh
./scripts/build-queue.sh .local/toolchain/blood --frozen test tools/releasewerk
```

The [pair ledger](../../parity/pairs/releasewerk.tsv) records the assertions reviewed against the upstream tests. It has no rows for `release-cloud-run.test.mjs`. That test passes in the reference sandbox on macOS, but its progress lines come before the TAP header, and [`pairwerk`](../pairwerk/README.md) rejects such a file.

Derived from n8n Werk under [Apache 2.0](../../LICENSE). See [NOTICE](../../NOTICE).

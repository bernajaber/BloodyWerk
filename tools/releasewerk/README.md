# Release commands

`releasewerk` is a Blood port of the scripts that publish a release at [the pinned Werk revision](../../upstream/werk.rev). It stages, publishes and verifies a GitHub release.

**These commands can change public data.** [`releasecheck`](../releasecheck/README.md) is the offline review tool. It has no network capability and it never writes a file or starts a workflow. To keep that rule, the commands with effects are in this separate tool. This tool uses the version, plan and updater rules of `releasecheck` and has no second copy of them.

The release identity is that of Werk, as in `releasecheck`: the repository `n8n-io/werk`, the old feed `n8n-io/werk-releases` and the `n8n-Werk` file names. BloodyWerk does not use this tool for its own packages.

## Commands

Run each command in the root of a Werk checkout.

| Command | Original script | Effect |
| --- | --- | --- |
| `feed FILE` | `release-assets.mjs` | Checks that a packaged app updates from the public repository without a token. |
| `assets` | `release-assets.mjs` | Checks the staged files and the three updater feeds. For the `build` operation, writes `release-evidence.json`. |
| `publish` | `release-publish.mjs` | Creates a draft, uploads files, or publishes an approved draft. |
| `delivery [--bridge]` | `release-delivery.mjs` | Downloads the public release and compares each file with its receipt. |

`assets`, `publish` and `delivery` read the same environment variables as the original scripts. `publish` accepts only a first attempt on `main` in the Werk repository.

## Boundaries

- All HTTPS requests go through the `Web` service. The native layer runs the system curl and sends the token on a private pipe. The token is never an argument, and it goes only to `api.github.com` and `uploads.github.com`.
- Downloads go to a private folder that the tool removes at the end.
- A draft continues only if its receipt matches the build run, the notes and the digest of each file. Only `recover` can remove an empty file that a failed upload left.
- The tool uploads and downloads one file at a time. The original scripts process four files at a time.

## Tests

The tests replace `Web` with a GitHub in memory. They use temporary folders, and they contact no service.

```sh
./scripts/build-queue.sh .local/toolchain/blood --frozen test tools/releasewerk
```

The [pair ledger](../../parity/pairs/releasewerk.tsv) records the assertions reviewed against the upstream tests.

Derived from n8n Werk under [Apache 2.0](../../LICENSE). See [NOTICE](../../NOTICE).

<img src="assets/icon.svg" width="64" height="64" alt="">

# BloodyWerk

[![Fast checks](https://github.com/bernajaber/BloodyWerk/actions/workflows/ci.yml/badge.svg)](https://github.com/bernajaber/BloodyWerk/actions/workflows/ci.yml) [![Full validation](https://github.com/bernajaber/BloodyWerk/actions/workflows/full.yml/badge.svg)](https://github.com/bernajaber/BloodyWerk/actions/workflows/full.yml)

BloodyWerk is an independent native port of [n8n Werk](https://github.com/n8n-io/werk) in [Blood](https://github.com/anomalyco/blood). It includes a desktop workspace, a command-line client and an optional authenticated server. The client and host share the same project, conversation, approval and tool implementations.

**Development preview.** Use a separate data directory and a disposable checkout when evaluating it. Some upstream features are still being ported. The data format is specific to BloodyWerk. Keep your original Werk data and backups.

## Try it on Apple Silicon

Use macOS 15 or newer and current Xcode Command Line Tools. The build installs Blood 0.0.25 under `.local/toolchain`, checks its digest and fetches dependencies using the committed lockfile.

```sh
git clone https://github.com/bernajaber/BloodyWerk.git
cd BloodyWerk
./scripts/build.sh desktop
./scripts/package-macos.sh --from-build
open --env BLOODYWERK_HOME="$(mktemp -d)" dist/BloodyWerk.app
```

That start uses a temporary data folder. Without `BLOODYWERK_HOME` the app uses `~/.bloodywerk`, and there it also deletes [archived conversations](packages/workspace/README.md#storage-and-scope) after their time.

The script creates an ad-hoc signed application, ZIP and DMG and checks the extracted binaries against the app. The local build has no Developer ID signature or notarization. The desktop launches the bundled `werk` process for each request. Keep the app bundle together.

## Use the CLI

```sh
./scripts/build.sh cli
export BLOODYWERK_HOME="$(mktemp -d)"
build/bin/werk --help
build/bin/werk rpc methods
build/bin/werk --model ollama/llama3.2 --policy read-only -p 'Describe this project'
```

The last example needs a running local Ollama server with the selected model. Choose the [provider and credentials](packages/models/README.md) appropriate to your setup. The temporary `BLOODYWERK_HOME` keeps test data apart. The app can send workspace context to the configured model and approved tools can change files. Review permissions before using a new project.

## Test and inspect

```sh
./scripts/ci.sh
./scripts/upstream.sh status
./scripts/upstream.sh review
```

**Green fast checks are not a validated release.** They cover Linux only, without release programs. A release needs a green Full validation run for its `v*` tag. [Continuous integration](docs/ci.md) lists what each workflow runs.

- [Upstream tracking](docs/upstream.md) explains the recorded revision, source inventory, API changes, patch review and explicit acceptance.
- [Behavioral parity](tools/parityreport/README.md) explains the dashboard and regression checks. [Paired trials](tools/pairwerk/README.md) documents isolation and verified reference reuse. [Rows without a path to a program](tools/reachcheck/README.md) lists claims that no shipped program supports yet.
- [Test turnaround](benchmarks/turnaround.md) records the cold and warm measurements and the build queue settings on both Macs.
- [Apple Silicon launch comparison](benchmarks/macos-66a1e77/README.md) includes six paired rounds, package sizes, raw samples and failed size limits.
- [Measurement guide](tools/benchwerk/README.md) defines the macOS comparison and raw samples.
- [Protocol](packages/protocol/README.md) covers the reference IPC channels, schemas and validation.
- [Workspace](packages/workspace/README.md) documents persistence, replay and recovery.
- [Server](apps/server/README.md) describes authentication, self-hosting and storage.
- [Tool isolation](packages/sandbox/README.md), [MCP](packages/connectors/README.md) and [memory](packages/knowledge/README.md) describe execution and data handling.
- [Review](packages/review/README.md) and [transcript rendering](packages/prose/README.md) describe artifact formats and supported presentation features.

The application and tests are Blood. Build, packaging and CI use shell and YAML. The compiler, official UI libraries, system frameworks, Git and other documented native utilities are external dependencies.

## License

Apache 2.0. See [NOTICE](NOTICE) and [third-party notices](notices).

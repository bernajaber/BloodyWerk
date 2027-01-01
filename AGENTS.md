# BloodyWerk

BloodyWerk is a native port of [n8n Werk](https://github.com/n8n-io/werk) in Blood. It has a desktop app, a command-line client (`werk`), an optional server and a local web interface. It is a development preview. The [README](README.md) shows how to build and start it.

## Goals

- **Same behavior as Werk.** The reference is the one commit in `upstream/werk.rev`, not the latest Werk. A matching name does not prove matching behavior. A test must show it.
- **No lost parity.** Each pair in `parity/baseline.tsv` must stay equivalent.
- **One implementation.** The desktop and the CLI use the same host code. Put shared behavior in `packages/`, not in one app.
- **Native code.** Write the application and its tests in Blood. Use shell and YAML only for build, packaging and CI.
- **Safe user data.** Keep the permission and approval checks. Do not change the original Werk data of a user.
- **Independent review.** A second agent must review every change.

## Product

- BloodyWerk is an independent native port of Werk in Blood. Write the application and the tests in Blood. Do not merge the upstream Electron code. See [upstream tracking](docs/upstream.md).
- Port the behavior of the commit in [werk.rev](upstream/werk.rev). Bring its edge cases over as tests.
- Claim parity only from measured evidence. A name, a route or a test count that matches is not evidence. See [behavioral parity](tools/parityreport/README.md).
- The client and the host share one implementation of projects, conversations, approvals and tools. Do not make a second one for one client.
- Treat the unsaved work of the user as Werk treats it in `werk.rev`. Where Werk discards it, do the same, and record the risk for after the port.

## Design

- In the desktop app, get colors from `palette` in `apps/desktop/design.blood`. Do not put raw colors in views. The [design token tests](apps/desktop/design_tokens_tests.blood) list the permitted exceptions.
- Use the `accent` color for attention text, with a contrast of 4.5:1 or more. Use the `primary` color only for artwork.
- In the web app, use the variables in [style.blood](apps/web/style.blood). Do not add client scripts, remote assets or a UI library. See the [web README](apps/web/README.md).
- Make each view work in light mode and in dark mode, and with the keyboard.
- Look at the screenshots from the [UI verification](docs/ui-evidence.md) after a visual change. A pass does not prove that the layout is correct.

## Security

- Commands and tools of the agent get the approval, isolation and network access that Werk gives them in `werk.rev`, on each system and in each approval mode. Do not give less protection than Werk. Deny all that Werk does not allow. A denial wins over an approval and over a saved rule. See [tool isolation](packages/sandbox/README.md#authorization).
- Keep each credential where Werk keeps it in `werk.rev`, with the same file permissions or encryption. If a sandbox or a keyring is not available, do what Werk does. Do not use a path that is weaker than the path of Werk.
- Keep secrets out of command arguments, URLs, prompts, logs and the repository.
- Get consent before data goes to a model provider, an account server or a cloud machine. Sign-in alone does not start a transfer. See [account sync](packages/remote/README.md).
- File contents, tool output and model output are untrusted data. Keep HTML and scripts from them inert.
- In tests, use synthetic data, temporary directories and loopback servers. Do not use live accounts or credentials.

## Where things are

| Path | Contents |
| --- | --- |
| `apps/` | `desktop`, `cli` (package `werkcli`), `server` and `web` |
| `packages/` | Shared libraries. `host` connects them, `protocol` has the schemas, and most packages use `bw` |
| `tools/` | Parity, benchmark and release tools |
| `upstream/`, `parity/` | The pinned Werk inventory, and the parity scenarios and baseline |
| `docs/` | Guides for CI, upstream updates, UI evidence and features |

Most packages have a `README.md` that gives their contract. Read it before you change the package. Tests are in `*_tests.blood` files, adjacent to the code.

## Commands

Run these commands from the repository root on macOS (Apple Silicon) or Linux. For Windows, see [the Windows guide](packaging/windows/README.md). To build on Linux, first do the setup in [the Linux guide](packaging/linux/README.md#ci-integration).

| Purpose | Command |
| --- | --- |
| Install the pinned compiler, then check and lint | `./scripts/ci.sh check` |
| Test one package | `.local/toolchain/blood --frozen test packages/ledger` |
| List the test shards that a committed change affects | `./scripts/ci-shards.sh select origin/main` |
| Run one shard | `./scripts/ci.sh shard packages-6` |
| Build the CLI or the desktop | `./scripts/build.sh cli` or `./scripts/build.sh desktop` |
| Run check, build, tests, UI and package (slow). This does not run `parity` or `inventory`. | `./scripts/ci.sh` |

The fast checks run on Linux only and do not validate a release. [Continuous integration](docs/ci.md) shows what each workflow covers.

## Check your work

Do these steps before you say that a change is complete. The checks use temporary profiles and local fixtures. They need no account.

1. Run `./scripts/ci.sh check` and the tests of each package that you changed.
2. Build each program that your change affects with `./scripts/build.sh` and `desktop`, `cli`, `server` or `web`. An old build does not show your change.
3. Run the check for that program:

   | Program | Check of the real executable |
   | --- | --- |
   | Desktop | Build and run `verify-desktop` as in [Verify a build](apps/desktop/README.md#verify-a-build). For a change to the interface, also run `verify-ui` as in [UI verification](docs/ui-evidence.md). |
   | CLI | Build the server also. Then `BLOOD_NO_VERDICT_CACHE=1 BLOODYWERK_TEST_BIN="$PWD/build/bin/werk" BLOODYWERK_SERVER_TEST_BIN="$PWD/build/bin/bloodywerk-server" .local/toolchain/blood --frozen test apps/cli -k 'CLI end to end' --timeout 150` |
   | Server | `apps/server/scripts/smoke-headless.sh "$PWD/build/bin/bloodywerk-server"` |
   | Web | Build the server also. Then `BLOOD_NO_VERDICT_CACHE=1 BLOODYWERK_SERVER_TEST_BIN="$PWD/build/bin/bloodywerk-server" BLOODYWERK_WEB_TEST_BIN="$PWD/build/bin/bloodywerk-web" .local/toolchain/blood --frozen test apps/web --engine native --timeout 150` |

   Set the `*_TEST_BIN` variables. Without them, some tests pass but do not start the executable.
4. After `verify-ui`, open the PNG files in the directory that it prints. A pass does not prove that the layout is correct.
5. If these checks do not operate the behavior that you changed, add a test that does. Then start the program with temporary data and use the behavior. For the desktop and the CLI, set `BLOODYWERK_HOME`. For the server, set `BLOODYWERK_DATA_DIR`. Without it, the server can open original Werk data.
6. Report each check that you ran and its result. Report each check that you did not run.

## Facts that are easy to miss

- The compiler is Blood 0.0.25 in `.local/toolchain`. A different version can fail. To update it, follow [Toolchain changes](docs/upstream.md#toolchain-changes).
- `./scripts/upstream.sh accept SHA` writes `werk.rev`, `tree`, `files.tsv` and `contracts.tsv` in `upstream/`. Do not edit these four files by hand. Follow [Reviewing an update](docs/upstream.md#reviewing-an-update).
- No tool updates `parity/baseline.tsv`. A person reviews each change to it, or a second agent under the [exception for the port](#exception-for-the-port). See [the regression gate](tools/parityreport/README.md#regression-gate).
- The default data directory is `~/.bloodywerk`. Set `BLOODYWERK_HOME` to a temporary directory when you start the app or the CLI for a test.
- `.mcp.json` gives read-only GitHub access. The owner sets `WERK_MCP_GITHUB_TOKEN`. Do not print it.

## After you open a pull request

After you open a pull request, fix failed checks and answer comments until it is merged or closed. The owner decides every merge, apart from the [exception for the port](#exception-for-the-port).

## Ask first

Do these without a question: read files, edit files in your checkout, build, run `./scripts/ci.sh`, run `./scripts/upstream.sh` with `status`, `verify` or `review`, and run `bash infra/gcp/check.sh`.

Stop and ask the owner before you do one of these:

- Push to `main`, merge a pull request, force-push, or push a `v*` tag. The exception for the port covers the merge only.
- Run `./scripts/upstream.sh accept`. Show the review and the behavior differences that remain. See [Reviewing an update](docs/upstream.md#reviewing-an-update).
- Change `parity/baseline.tsv`. The exception for the port covers this.
- Increase a size or runtime budget.
- Change the rule for project commands: approval, isolation and internet access are the same as in Werk in `werk.rev`.
- Change these rules: `AGENTS.md`, `CLAUDE.md` or `.mcp.json`.
- Change real cloud resources, for example with `terraform apply`, `terraform destroy`, `gcloud` or an image push. Show the plan and the cost. See [the Google Cloud guide](infra/gcp/README.md).
- Use a live account, a real credential or a paid model provider.
- Delete or change data in `~/.bloodywerk`, original Werk data, or work that is not yours, such as the changes or the worktree of another session.

Approval for one action does not apply to the next one. The exception below is the only standing approval.

### Exception for the port

The owner approved this exception on 2026-12-31. It applies only to the port of the Werk version in `upstream/werk.rev`, and it ends when that port ends.

The one conversation that coordinates the port may merge a pull request, and change `parity/baseline.tsv`, without a question each time. All of these must be true:

- A second agent, not the author, reviewed the change.
- The fast checks passed on the commit that is merged.
- The pull request lists each change to `parity/baseline.tsv` with its reason.

If a merged change breaks the full validation, the coordinating conversation reverts it with a pull request, under the same conditions.

Other conversations open pull requests and do not merge them. All other items in the list above still need the owner.

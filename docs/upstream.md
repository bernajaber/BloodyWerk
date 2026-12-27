# Keeping BloodyWerk aligned with Werk

The port tracks a specific n8n-io/werk commit in [werk.rev](../upstream/werk.rev). Each update is a source review. The two implementations use different languages and runtimes, so blindly merging the upstream branch would put the Electron code back into the project.

| Command | Result |
| --- | --- |
| `./scripts/upstream.sh status` | Compare the pin to GitHub's current main branch without changing it. |
| `./scripts/upstream.sh verify` | Recreate the inventory and wire contract from the pinned Git tree. A mismatch fails. |
| `./scripts/upstream.sh review` | Fetch upstream main into an isolated bare Git mirror and produce an impact report and full patch under `build/upstream/`. |
| `./scripts/upstream.sh review SHA` | Review one exact upstream commit using its full 40-character ID. |
| `./scripts/upstream.sh accept SHA` | Validate the reviewed range, check its candidate snapshot again and replace the local tracking files. |

## Reviewing an update

1. Run the review command. Read `build/upstream/changes.txt` for affected areas and `build/upstream/werk.patch` for the actual changes. Check renamed paths and files in the unmapped area first. Large binary patches are local build output.
2. Reproduce behavior changes in Blood, bringing new edge cases over as tests. Check any cross-package effects. In particular, compare schemas, event names, CLI outputs, persistence migrations, permissions, terminal paths and startup costs. The command index catches names and option definitions. Field changes inside an existing command require inspecting the patch.
3. Run tests and verify the relevant app workflows. Compare the candidate [contracts](../upstream/contracts.tsv) against the implemented calls. Record unresolved behavior differences before accepting a new baseline.
4. Run `./scripts/upstream.sh accept SHA` with the exact SHA printed in the review, then `./scripts/ci.sh`. Commit the implementation, tests and four files under `upstream/` together. The accept command never commits, pushes, publishes or changes port code.

[files.tsv](../upstream/files.tsv) indexes every upstream object by Git blob ID, primary review area, file kind and path. Assignment is a routing hint. Neither file presence nor a matching RPC name proves behavior parity. File modes and the complete directory structure are covered by the pinned Git tree hash. The mirror reads snapshots without checking out the reference tree or running its build scripts.

## Toolchain changes

Update Blood separately. Pin its version in [workspace.blood](../workspace.blood), update the release digests in [bootstrap.sh](../scripts/bootstrap.sh), regenerate `package.lock` and test the workspace on each supported runner. Blood is pre-alpha. The exact compiler and the bundled standard library must stay together.

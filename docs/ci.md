# Continuous integration

Two workflows check this repository. **Green fast checks are not a validated release.**

| | [Fast checks](../.github/workflows/ci.yml) | [Full validation](../.github/workflows/full.yml) |
| --- | --- | --- |
| Starts on | pushes to any branch, pull requests, manual | pushes to `main`, manual, `v*` tags |
| Systems | Linux | Linux, macOS, Windows |
| Runs | check, lint, parity inventory, affected test shards | every fast check and shard, release builds, the suite with release programs, UI, packages, size and runtime budgets, storage, infrastructure, parity, dashboard |

The fast checks aim to finish within 120 seconds. The last job prints the elapsed time and warns above the target. It never drops a test to meet it.

## Not covered by the fast checks

- macOS and Windows.
- Tests that need a release program. They report a skip and run in the full workflow.
- UI evidence, packages, size and runtime budgets, storage, infrastructure and paired parity.

Every change that lands on `main` starts a full run. Runs on `main` go one at a time. A change that lands during a run waits, and a newer one takes its place in the queue, so the last revision is always validated but an intermediate one may not be.

The Windows protocol comparison is part of every full run. The parity baseline has Windows pairs, so a run without that comparison reports all of them as lost.

## Test selection

`scripts/ci-shards.sh` divides the test files into 16 fixed shards. A selected shard always runs whole.

In the fast checks, a push is compared with the last green push of the same branch. A pull request is compared with its base. The selection includes changed packages, every package that depends on them, packages whose source names a changed file, and all tools. Changes to shared files such as `package.lock`, scripts or workflows select every shard. So does any change the script cannot attribute to a package.

Most packages depend on `bw`, so changing it selects every shard. `scripts/ci-shards.tsv` places the slowest files to balance the shards. Other files, including new ones, get a shard from a hash of their path.

```sh
./scripts/ci-shards.sh select origin/main
./scripts/ci.sh shard packages-6
```

## Compiler cache

The cache holds compiled objects and fetched packages. Its key contains the system, architecture, shard and the hashes of the compiler bootstrap, Linux setup scripts and `package.lock`. Linked test programs and verdicts are removed before saving, and the tests run with `BLOOD_NO_VERDICT_CACHE=1`.

A second cache holds the Ubuntu packages, because the mirror sometimes takes ten minutes. Its key contains the runner image version and the hash of `scripts/linux/install-deps.sh`. `apt` checks each archive against the stored package lists. It verifies the signature of those lists only when it downloads them, so the cache is trusted as much as the runs allowed to save it.

Only full runs on `main` and manual runs save these caches. Fast checks on pushes and pull requests only restore them. GitHub also limits a manual run on a branch to that branch's cache. Without a cache the same checks run and take longer.

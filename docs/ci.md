# Continuous integration

Two workflows check this repository. **Green fast checks are not a validated release.**

| | [Fast checks](../.github/workflows/ci.yml) | [Full validation](../.github/workflows/full.yml) |
| --- | --- | --- |
| Starts on | pull requests, pushes to `main`, manual | pushes to `main`, manual, `v*` tags |
| Systems | Linux | Linux, macOS, Windows |
| Runs | check, lint, parity inventory, affected test shards | check, lint, inventory, every shard, release builds, the suite with release programs, UI, packages, size and runtime budgets, storage, infrastructure, parity, dashboard |

The fast checks aim to finish within 120 seconds. The last job prints the elapsed time and warns above the target. It never drops a test to meet it.

## Not covered by the fast checks

- macOS and Windows.
- Tests that need a release program. They report a skip and run in the full workflow.
- UI evidence, packages, size and runtime budgets, storage, infrastructure and paired parity.

Every change that lands on `main` starts a full run. Runs on `main` go one at a time. A change that lands during a run waits, and a newer one takes its place in the queue, so the last revision is always validated but an intermediate one may not be.

The Windows protocol comparison is part of every full run. The parity baseline has Windows pairs, so a run without that comparison reports all of them as lost.

## Full validation

The run is divided so that nothing waits for a step it does not need. The macOS jobs decide its length, because GitHub runs few of them at a time.

| Job | Starts | Does |
| --- | --- | --- |
| build | at once | the release programs. macOS builds them in two jobs: `cli` (what most tests start) and `app` (the rest, with the servers) |
| test on macOS, early | at once | tests that start no release program: `host-1`, packages and tools |
| test on macOS | after the `cli` build | the longest of the rest: desktop, `host-5` and `host-6` |
| test programs on macOS | after both builds | package and tool tests that start a program, and `host-2` to `host-4` |
| test on Linux | after the Linux build, one job per shard | every test, with the compiled objects of the fast checks |
| reference | at once | the pinned Werk tests and the native tests that need PostgreSQL |
| ui, package | after the build, on macOS also after the reference | interface evidence, packages, size and runtime budgets |
| dashboard | after the tests and references | joins the records and compares them with the baseline |

`scripts/ci-shards.sh` marks a test file as one that starts a program when it names a release program variable, or belongs to `apps/cli` or `packages/terminalhost`. `host-1:programs` means those files of the shard and `host-1:others` the remaining ones. The early jobs point the variables at a path that does not exist, so a test that needs a program and runs too early fails instead of skipping.

In a macOS job, a space separates compiler runs and a plus sign joins shards in one. Without compiled objects, compiling dominates the time, and it depends on how many tests one run holds. Measured on macos-15 with an empty store:

| One compiler run over | Tests | Time |
| --- | --- | --- |
| one `host` shard | 157 to 232 | 155 to 601 s, the first of a job is the slowest |
| two `host` shards | 357 and 393 | 485 and 586 s |
| four `host` shards | 750 | 1180 s |
| all packages and tools, early part | 5276 | 835 to 1000 s |
| both desktop shards | 1969 | 395 to 625 s |

The same tests took up to 2 times longer from one run to the next, so compare several runs before regrouping.

Each `host` shard has its own macOS job, so a free runner always finds a short job. macOS jobs of other workflows take the same five runners. In three runs on `main` they used 16 to 24 minutes of runner time, so do not start one during a full run.

### Parity records

A selected native test runs once per platform, in its test shard. The parity comparison reads that same verdict instead of compiling and running the test again. Each compiler run writes `build/evidence/PLATFORM/native-NAME-N.json` and each reference job writes `reference.json`. `scripts/parity-join.sh` joins them.

- Records hold test names, states, counts and digests. Raw output stays on the runner.
- The join lists every test file of the revision. If one has no run, or two, it stops with an error, so a lost shard cannot shrink the counts.
- Records of another revision, platform, compiler or reference input are refused.
- The two scratchpad tests that need PostgreSQL skip in their shard. Their result comes from the reference job.

`./scripts/parity.sh` still measures one platform alone, on one machine.

## Test selection

`scripts/ci-shards.sh` divides the test files into 16 fixed shards. A selected shard always runs whole.

In the fast checks, a pull request is compared with its base and a push to `main` with the last green push. A branch without a pull request starts no check: open a draft to test it. The selection includes changed packages, every package that depends on them, packages whose source names a changed file, and all tools. Changes to shared files such as `package.lock`, scripts or workflows select every shard. So does any change the script cannot attribute to a package.

Most packages depend on `bw`, so changing it selects every shard. `scripts/ci-shards.tsv` places the slowest files to balance the shards. Other files, including new ones, get a shard from a hash of their path.

```sh
./scripts/ci-shards.sh select origin/main
./scripts/ci.sh shard packages-6
```

## Compiler cache

The cache holds compiled objects and fetched packages. Its key contains the system, architecture, shard and the hashes of the compiler bootstrap, Linux setup scripts and `package.lock`. Linked test programs and verdicts are removed before saving, and the tests run with `BLOOD_NO_VERDICT_CACHE=1`.

A second cache holds the Ubuntu packages, because the mirror sometimes takes ten minutes. Its key contains the runner image version and the hash of `scripts/linux/install-deps.sh`. `apt` checks each archive against the stored package lists. It verifies the signature of those lists only when it downloads them, so the cache is trusted as much as the runs allowed to save it.

Only pushes to `main` and manual runs save these caches. Pull requests only restore them. The fast checks save the Linux test shards. The full validation saves the release programs and the macOS package and tool tests, one cache per job. The macOS `host` and desktop tests save none: with a cache, two runs on `main` reused 43 of 549 and 1 of 1908 of their objects, and all caches together pushed the repository over the limit below, which evicted useful ones. A `v*` tag restores no compiled objects, so a release is built from zero. GitHub also limits a manual run on a branch to that branch's cache. Without a cache the same checks run and take longer.

GitHub keeps 10 GB for the repository. After each run on `main`, [trim-caches.yml](../.github/workflows/trim-caches.yml) deletes the older copies of each cache. No other workflow may delete one.

Each test run prints a profile. `check` is the compiler reading and type checking the program. It takes 40 to 60% of a run that reuses every object, and no cache shortens it. `emit` and `link` build the test programs, and `test_run` is the tests themselves.

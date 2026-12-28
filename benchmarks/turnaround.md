# Turnaround of paired checks

## Same-revision comparison on Apple M1

Two consecutive development runs used the same clean clone at [6122e0d](https://github.com/bernajaber/BloodyWerk/commit/6122e0d898ba2c5744fca8b00c35e93153e74a6b), Blood 0.0.25, Node 24.22.3, pnpm 12.4.2 and [Werk 81ba23b](https://github.com/n8n-io/werk/commit/81ba23b4a2e256d3b30e9b628ad0676ee753e8ae). The Mac had 8 cores and 16 GiB of RAM. The clone started with the verified toolchain and Git mirror, an empty reference cache and no previous build directory. Both runs used `BLOODYWERK_BUILD_MODE=--dev` and `/usr/bin/time -l ./scripts/parity.sh incremental`. Other checkouts shared the machine.

| Observation | First run | Repeat |
| --- | ---: | ---: |
| Wall time including build queue | 3,339.72 s | 959.45 s |
| User CPU time | 838.54 s | 358.72 s |
| System CPU time | 219.26 s | 71.64 s |
| Original files executed | 121 | 0 |
| Verified reference files reused | 0 | 121 |
| Paired executions with both outcomes | 1,034 | 1,034 |
| Incomplete executions | 0 | 0 |
| Baseline pairs retained | 361/361 | 361/361 |

The repeat finished **3.48× as fast** and saved 39 minutes 40 seconds of elapsed time. The 121 receipts covered 327.624 seconds of original Node execution summed over parallel jobs. Dependency setup, warm compiler caches, other workloads and queue delays also changed. This single pair cannot isolate the time saved by any one change.

The plan contained 1,736 mappings. Each run recorded 978 equivalent, 42 partial, 14 divergent and 3,089 pending out of 4,123 registrations. Both native selections ran with `BLOOD_NO_VERDICT_CACHE=1`. The comparison rejects a cached native pass. The two results tables were byte-identical, as were the two lists of equivalent keys. Their SHA-256 digests were

| File under `build/parity/macos/` | SHA-256 |
| --- | --- |
| `results.tsv` | `0385b6d4c7dae5afbd447d14be1bae326989e5572beb6eab1797c69c8f87786e` |
| `equivalent.tsv` | `be556f6ce2c736602a5b0540538911fa471222958353da44130b50652a26df6a` |

Preserve each report directory before repeating the command. The [reference cache guide](../tools/pairwerk/README.md) describes provenance, invalidation, isolated execution and receipt checks. Use a fresh clone and the standard full CI run for release validation.

## Tuning the shared build queue

Use `scripts/build-queue.sh --status` for a snapshot of waiting tickets, limits and pressure. `--directory` locates the private queue for this user. The tab-separated job log records submission, acquisition and completion in Unix milliseconds, wait and active time in milliseconds, slot limit, assigned lane, command category, exit status, initial and final pressure and compiler worker setting. Earlier rows predate the worker field. A ticket waiting for exclusive access to one checkout contributes to its total wait time but does not hold a machine slot.

On the 8-core Mac the first two live windows saw 67 completions in 1,122 seconds with two slots and 153 in 2,224 seconds with three. Median waits rose from 69.77 to 91.42 seconds. These counts include failed commands. Changes in the mix of graph sizes and overlapping jobs make direct performance attribution unreliable. Later host and desktop test builds occupied slots for over 13 minutes apiece. The working setting is two heavy slots with three compiler workers each. A third single-worker slot admits only direct compiler checks or lints under normal memory pressure. A controlled launcher test kept both heavy slots busy for five seconds. The direct check and lint waited 23 and 578 ms, while a shell wrapper and an explicit two-worker check waited 4.92 and 4.80 seconds. This tests admission rules with stand-in commands.

On the 10-core, 16 GiB Mac, each configuration ran three concurrent frozen checks of the host, server and CLI in fresh archives of `cad36ea5a03ed405faa9ee4a0bdb6646f2e16c18`. All nine passed with normal memory pressure and no new swapouts in the controlled batches.

| Slots × workers | Batch time | Maximum wait | Minimum CPU idle | Other queued work overlapping |
| --- | ---: | ---: | ---: | ---: |
| 2 × automatic | 10.318 s | 6.311 s | 0% | 0 s |
| 2 × 2 | 15.133 s | 7.632 s | 40% | 6.914 s |
| 3 × 2 | 10.285 s | 0.938 s | 16% | 0.892 s |

Each configuration ran once. System and dependency caches stayed warm. In a separate mixed workload, 45 of 480 samples showed elevated memory pressure and the machine recorded 29,556 swapouts. The working setting there is two slots with two workers for more CPU headroom.

Change the per-user settings with `--slots N`, `--workers N` or `--workers auto`, and `--check-slot on` or `--check-slot off`. The extra check slot requires a two-slot configuration. Settings apply to new admissions. A shell, build or native test always uses a heavy slot. The queue holds no application credentials or command arguments.

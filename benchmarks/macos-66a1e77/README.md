# Apple Silicon launch comparison, 28 December 2026

BloodyWerk [66a1e77](https://github.com/bernajaber/BloodyWerk/commit/66a1e77b27360307654597df2b87d9137d06d64f) used a clean release build. The baseline used the verified publisher ZIP and DMG from [Werk v0.1.106](https://github.com/n8n-io/werk/releases/tag/v0.1.106) at `f7207bcd8f8a203313e85d697751930e318c0640`. The separate behavior tests use [the pinned Werk source](../../upstream/werk.rev). This comparison covers launching a fresh profile during the port. Feature coverage and resource use will change as integration continues.

Each of six rounds launched both apps in alternating order on the same 8-core Apple Silicon Mac running macOS 27.2.1. The shared build queue reserved the machine for this run. The one-minute system load ranged from 4.35 to 12.39, so other system activity may have affected the timings. The observer sampled for 10 seconds and measured idle behavior during seconds 8–10. The values below are medians. A visible window can precede interactive content. RSS sums the app and child processes and may count shared pages more than once.

| Metric | n8n Werk | BloodyWerk | Change |
|:---|---:|---:|---:|
| App bundle | 410.809 MiB | 19.892 MiB | 20.65× smaller |
| Main executable | 0.051 MiB | 6.283 MiB | 123.99× larger |
| All Mach-O files | 300.121 MiB | 19.315 MiB | 15.54× smaller |
| DMG | 161.241 MiB | 9.446 MiB | 17.07× smaller |
| Update ZIP | 155.580 MiB | 11.903 MiB | 13.07× smaller |
| System libraries, launcher | 1 | 16 | 16.00× more |
| System libraries, entire bundle | 74 | 21 | 3.52× fewer |
| Regular files | 1338 | 16 | 83.63× fewer |
| Mach-O file count | 129 | 5 | 25.80× fewer |
| Time to first visible window | 722.57 ms | 244.78 ms | 2.95× lower |
| Startup peak RSS | 928.164 MiB | 111.992 MiB | 8.29× smaller |
| Peak RSS over 10 seconds | 928.164 MiB | 111.992 MiB | 8.29× smaller |
| Idle RSS | 925.805 MiB | 103.781 MiB | 8.92× smaller |
| Idle threads | 112.5 | 5.5 | 20.45× fewer |
| Idle processes | 15 | 1 | 15.00× fewer |
| Idle file descriptors | 478.5 | 7 | 68.36× fewer |
| CPU time over 10 seconds | 3326.62 ms | 177.49 ms | 18.74× lower |
| Idle CPU, share of one core | 0.8640% | 0.0088% | 97.75× lower |

Werk's main executable loads the separate Electron framework. The Mach-O total includes code from the framework and all helpers. The library counts cover distinct direct system imports. The idle CPU result is close to the measurement floor.

All eight [runtime checks](../macos-runtime-budget.json) passed. Two [packaging limits](../macos-budget.json) failed. The signed main executable exceeded 6 MiB by 297,040 bytes and the ZIP exceeded 11 MiB by 947,161 bytes. The limits remain in force.

The [raw observations](paired.json) include the artifact digests, library inventories, process samples and trial order. See the [measurement guide](../../tools/benchwerk/README.md) for the workload and isolation boundaries. Run these commands from the repository root to check the samples and reproduce the comparison.

```sh
mkdir -p build
tools/benchwerk/build.sh build/benchwerk
build/benchwerk compare benchmarks/macos-66a1e77/paired.json
build/benchwerk budget benchmarks/macos-66a1e77/paired.json benchmarks/macos-runtime-budget.json
```

# Behavioral parity report

`parityreport` joins measured outcomes to the pinned Werk inventory. It runs offline in Blood and generates a standalone HTML dashboard without JavaScript. Its links point to the referenced sources and local artifacts. It never launches either application or infers a behavioral match from names, routes, declarations or test counts.

## Run from the repository root

```sh
blood --frozen build parityreport.main -o build/parityreport
build/parityreport --platform all --revision "$(git rev-parse HEAD)" \
  --evidence build/parity/results.tsv --out build/parity \
  --baseline parity/baseline.tsv
```

Supply the full, lowercase, 40-digit Git SHA of the implementation actually tested. The command above assumes a clean checkout tested at HEAD. Use `--platform macos`, `linux` or `windows` to report one platform. Omit `--baseline` to render without a prior comparison. A header-only evidence file is valid and shows all cases as pending.

The output directory receives three files.

| File | Contents |
| --- | --- |
| `index.html` | Summary, area and platform breakdowns, source links, expandable evidence and gate diagnostics |
| `report.json` | Versioned counts, complete inventory, per-platform results and gate findings |
| `equivalent.tsv` | Sorted candidate baseline of valid, in-scope equivalent pairs |

Keep the protected baseline outside the generated files. A single-platform candidate contains only that platform. Review any changes against the previous baseline before adopting a candidate. A failed run can produce a candidate with fewer keys. The tool never advances a baseline.

## Inputs

The reference files are `upstream/werk.rev`, `upstream/files.tsv`, `parity/scenarios.tsv` and `upstream/contracts.tsv`. The reporter also reads [reviewed conditions](../caseguard/reviewed.tsv), [reviewed expansions](../caseguard/expansions.tsv), their [stamp](../caseguard/expansions.sha256) and [platform exclusions](../../parity/exclusions.tsv). It checks paths, areas and blobs against the manifest. Manual exclusions apply even when importing evidence or checking a platform outside the selected scope. A newly excluded baseline pair stays pending and triggers a regression. Use the reviewed inventory from `caseindex`, which verifies the scenario index against the source snapshot. The reporter cannot reconstruct a deleted declaration from its file's blob ID alone.

The evidence input is one UTF-8 TSV with this exact header. Each row has eight tab-separated fields, including the empty fields. Do not quote or escape the fields as CSV. Use a single line for the detail.

```text
key	platform	status	pin	revision	native	evidence	detail
```

| Field | Required value |
| --- | --- |
| `key` | First column of the scenario index, or the first two contract columns joined with `:`, such as `invoke:abortConflicts` |
| `platform` | `macos`, `linux` or `windows` |
| `status` | `equivalent`, `partial`, `divergent` or `pending` |
| `pin` | Exact Werk SHA from `upstream/werk.rev` |
| `revision` | Exact implementation SHA passed to `--revision` |
| `native` | Repository-relative native test file and positive line number, such as `apps/desktop/pane_layout_tests.blood:42`, or empty |
| `evidence` | Repository-relative artifact path, or empty |
| `detail` | Single-line explanation of the observed result, limitation or gap |

Both references are mandatory for `equivalent`. All supplied references are checked. Use `/` separators, no parent traversal or symlinks, and existing nonempty regular files. A native path must identify a real line of UTF-8 text. Each input and referenced file is limited to 64 MiB. The report records the SHA-256 of the exact evidence bytes. Keep artifacts under the output directory, for example `build/parity/evidence/run.json`, so their relative links survive publication. Publish only suitable evidence and detail text.

The runner determines whether the compared behaviors match. The report validates the records, identifiers, revisions and files. A digest identifies the artifact inspected at generation time. It does not establish the correctness of the comparison or bind a local checkout to a Git commit by itself.

### Dynamic evidence

A [reviewed literal loop](../caseindex/README.md#review-a-literal-loop) can earn one result per approved platform. For any non-pending claim the report requires a canonical schema 3 file under `build/` named `evidence/<scenario-id>.json`. It checks the complete ordered child list against the approved loop, verifies run identity and comparison status, and reopens every native source to check its digest, namespace, literal declaration and line. The TSV must cite the first native child. A skipped child, a stale review or an absent observation cannot preserve an equivalent baseline. A fully observed native assertion failure is divergent.

## Denominators

- **Behavioral pairs** equal the number of `test`, `skip` and `dynamic` declarations times the number of selected platforms. Each pair has exactly one status. Only `equivalent` enters the numerator. Skip markers and dynamic declarations each contribute one pair per platform, regardless of possible runtime expansion. A skip row can accept measured evidence only on hosts allowed by a [reviewed literal condition](../caseindex/README.md#review-a-literal-platform-condition). Unreviewed dynamic declarations and unreviewed skips stay pending. The report makes no estimate of undiscovered behavior.
- **File coverage** counts each upstream test file once, including fixtures. Indexed files have at least one scenario or fixture row. Files with results have at least one non-pending behavioral pair. A fully equivalent file has behavioral cases and every one matches on every selected platform. Fixture rows appear in the evidence view and never enter behavioral totals.
- **Public contracts** use separate operation, push-event and CLI-option denominators. Each contract also has one result per selected platform. Matching names alone receive no credit.

The JSON schema is `1`. The top-level `pin` and `revision` apply to every valid row. `inventory` counts declarations once. `totals` aggregates the selected scope, `platforms` splits it, and `areas[].platforms` provides the feature breakdown. `files[].scenarios[].results` and `contracts[].results` hold individual outcomes. `unreported` is a subset of pending pairs without a valid record. These results have `reported: false`. An explicit pending row has `reported: true`. An approved skip expression appears in the optional `condition` field on the original scenario. Empty optional reference and detail fields are omitted.

## Regression gate

The optional baseline is a UTF-8 TSV of previously equivalent pairs, one pair per row, with this exact header.

```text
platform	key
```

Every selected baseline pair must still be equivalent. A missing measurement, downgrade, newly skipped case or removed key fails the gate even if new matches make the total increase. A platform run checks baseline losses only for that platform. All submitted evidence rows are validated, including rows outside the selected scope. Duplicate pairs invalidate every copy. Unknown keys, stale SHAs, invalid paths and non-pending claims for ineligible hosts, unreviewed skips, unreviewed dynamic declarations or fixture rows fail validation. Missing or rejected records remain pending for inventory keys. An unindexed test file remains visible and fails the gate.

| Exit | Meaning |
| --- | --- |
| `0` | Valid report with no in-scope baseline losses. Pending or divergent cases can still exist. |
| `1` | Bad arguments, unreadable input, malformed inventory, header or baseline, or output failure. Do not publish files from this invocation. |
| `2` | Report rendered with validation failures or regressions. Inspect `gate.errors` and `gate.regressions`. |

Run `blood --frozen test tools/parityreport` for the isolated fixtures. They include stale pins, lost keys, duplicate evidence, invalid references, missing files, escaping and JSON round trips.

### Rows that no program reaches

A `full` row needs a program that has the behavior, not only a test of the code. A row without one is `partial`, and its detail says what the programs lack. The 47 rows with the status `not connected yet` are an exception for now: they stay `full` while the work to connect them is open, and get no new protection. [parity-unreached.tsv](../../docs/parity-unreached.tsv) lists host rows that stay `full` although their evidence has a gap. Each line has the Werk file and line, a status and the technical reason. No tool reads it.
A `full` row needs a program that has the behavior, not only a test of the code. A row without one is `partial`, and its detail says what the programs lack. The 40 rows with the status `not connected yet` are an exception for now: they stay `full` while the work to connect them is open, and get no new protection. [parity-unreached.tsv](../../docs/parity-unreached.tsv) lists host rows that stay `full` although their evidence has a gap. Each line has the Werk file and line, a status and the technical reason. No tool reads it.

| Status | Meaning |
| --- | --- |
| `not connected yet` | The code and its test exist, but no program has all of the behavior. |
| `not used by Werk's programs` | The app, the CLI and the server of Werk do not use the behavior either. |
| `reachable, test incomplete` | A program has the behavior, but no test checks all of it through the code that the program uses. |

Some memory rows are `partial` although Werk's programs do not run the lowered behavior either, and their detail says so. They are `partial` because the same test also checks something that is used: code that Werk's programs run, such as the memory store or the saved rejections, or a rule that our programs apply in a different way, such as the duplicate check. A row stays `full` with the status `not used by Werk's programs` only when every assertion concerns code that no Werk program uses, and our programs either do the same or do not have it in use.

### Mods that Werk writes as code

Many Werk tests write a mod as code. The native test may use a JSON mod when every assertion of the Werk test holds through the native declaration. The detail then says that the Werk mod runs a host script. Otherwise the row is `partial`.

### Reviewed baseline for Werk `81ba23b4a2e256d3b30e9b628ad0676ee753e8ae`

The regression gate protects 7,860 platform and scenario combinations. Of those, 3,346 run on Linux, 3,327 on macOS and 1,187 on Windows. A scenario can be protected on more than one platform. There are still 4,123 upstream registrations per platform.

| Evidence run | BloodyWerk revision | SHA-256 of the downloaded BloodyWerk-parity archive |
| --- | --- | --- |
| [52222522161](https://github.com/bernajaber/BloodyWerk/actions/runs/52222522161) | `26c40839b6d5e762c5d1a84bdc352e5d5fe3bbe9` | `903f47fb087952a386baa144deff187153668461ab36de129e5572025055d821` |
| [52232063789](https://github.com/bernajaber/BloodyWerk/actions/runs/52232063789) | `66a1e77b27360307654597df2b87d9137d06d64f` | `bba77f7f45e54f1e3564a1d3792502bed1570a89f1edd50d9cffc8a7f530ec58` |
| [52251316715](https://github.com/bernajaber/BloodyWerk/actions/runs/52251316715) | `6e69f80c0cc2f4b3c95d6f649ed5715d881e1640` | `a63be436d368ac591b231ba92328ef43f3b3d146b63d073afd98a8efb13a91aa` |
| [52262681870](https://github.com/bernajaber/BloodyWerk/actions/runs/52262681870) | `72be58b9ad3233b190be097a74040ed5cf360648` | `01d57c4cfeea69233eccd03e88aed72aedc5e4da2a209463f584caf5cfd29565` |
| [53051324535](https://github.com/bernajaber/BloodyWerk/actions/runs/53051324535) | `36e10f101190b9009d6bded4071f41d0508bd6f0` | `e48f9c84dc433ec356aa72e2b2dcc1fdded1025ea800341eb8dbd21eaf9d0f6e` |
| [53057005160](https://github.com/bernajaber/BloodyWerk/actions/runs/53057005160) | `0e1bf4e14e4b9e8e649f0012a55e1d37ec286e24` | `f1e18f6c1f905e672e4f438b8e85acc733048f69eb5df52ebc3c0bc202fd17f2` |
| [53073859852](https://github.com/bernajaber/BloodyWerk/actions/runs/53073859852) | `4b213e93bd01dd8552c904015829b00ad1baf46e` | `e0b04d17a376a845705b8bbb9536afe14fd8ab89e18ea1a98a65947c7bab9760` |
| [53077379469](https://github.com/bernajaber/BloodyWerk/actions/runs/53077379469) | `f271e10dcbe7f04aa34e333ee0bd1ce4f0f1b6aa` | `883c1d54b47a63ceef35ab6c01bee2abdb9e211521e8359b1e055674b79f13b6` |
| [53081362387](https://github.com/bernajaber/BloodyWerk/actions/runs/53081362387) | `a45102ea77f99e23d3bc235d9f2a19a134b9d249` | `230b11bc2f1c28be7cf5cc65165f072a119536fa4bd484bc22f67b604e5d89b6` |
| [53085357416](https://github.com/bernajaber/BloodyWerk/actions/runs/53085357416) | `f905ab44eff0a5f9e2ed9fb852db54a0cf603c11` | `b12d6d95e296ddb6edc63e21a1e7a7298b09ae2d12522470149e973f89cbcd31` |

The first two aggregate reports validated the same pin and retained all 361 earlier protections with zero evidence errors. Other jobs in these workflows had failures. For this review, 2,914 pairs were equivalent in both reports with unchanged native file and line, comparison detail, test name and full scope. The union with the previous baseline added 2,557 protections. Four earlier protections stayed in place despite line changes. Every retained pair appears in both reports. CI never promotes a candidate on its own.

The second review added 2,887 protections on Linux and macOS. The two latest platform reports passed their individual gates. The earlier aggregate lacked Windows results and failed its gate, so this review kept the existing Windows protections unchanged. Both workflows also had failures outside parity.

The two Linux and macOS runs shared 5,710 full, uncached matches with the same original identity, native name, file, line, file digest, assertions, contract links and comparison detail. The review retained the 5,656 whose native files still matched the combined checkout and preserved every previous protection. Replaying the last aggregate with the reporter and sources from `72be58b` checked all 5,805 protected pairs with no losses or validation errors.

The third review added 1,660 protections: 750 on Linux, 728 on macOS and 182 on Windows. Both workflows passed completely on `main`, with no lost pair, no validation error and no incomplete run. Each added pair was equivalent in both aggregate reports with the same comparison detail. Only the revision differs, and for two added pairs on Linux and the same two on macOS also the line of the native test. All 5,805 earlier protections stay.

A later review of the source removed eight of these additions, four scenarios of `packages/host/test/auto-gate.test.ts` (118, 204, 247 and 298) on Linux and macOS. Their tests pass, but the running app does not use the automatic review, so the behavior is not equal yet. Their rows are `partial`.

The fourth review removed 668 protections, 321 on Linux, 320 on macOS and 27 on Windows. The owner decided this on 2027-01-01, because no program reaches that code or the programs do something different. Their rows are `partial` and say what is missing. A row can return when a program has the behavior and two validations find it equal.

The same review added 976 protections: 13 on Linux, 13 on macOS and 950 on Windows. Each added pair was equivalent with the same comparison detail in runs 53073859852 and 53077379469. Both runs passed completely, on branches that `main` received without a change. Pairs with the status `not connected yet` were not added. Of the added Windows pairs, 22 have the status `reachable, test incomplete`.

The fifth review added 100 protections: 49 on Linux, 47 on macOS and 4 on Windows. Each added pair was equivalent with the same comparison detail in runs 53081362387 and 53085357416. Both runs passed completely, on branches that `main` received without a change. Pairs with the status `not connected yet` were not added.

The scenario `packages/host/test/checks-gh.test.ts` 417 is no longer protected, by decision of the owner on 31 December 2026. The app adds "Made with BloodyWerk" to the pull requests that it creates, and Werk adds its own name and logo. The row is `divergent`.

The scenario `packages/host/test/file-watch.test.ts` 60 is no longer protected on Linux and macOS. No screen uses the file watch, only `werk rpc watchFiles`. The row is `partial`.

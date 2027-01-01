# Rows without a path to a program

`reachcheck` finds rows with scope `full` whose native test needs a function that no shipped program reaches. It reads `parity/pairs/*.tsv` and [the reviewed expansions](../caseguard/expansions.tsv). It reads source text only. It does not compile, build or start anything.

## What the result means

- **Unreached does not prove that behavior is missing.** A program can have the same behavior through other code.
- **Reached does not prove parity.** It only shows that a program can call the function. The program can call it in another way or never in practice.
- **Uncertain means that the tool cannot decide.** Such a row can hide a real gap. The gate does not check it.
- A row that is not reported can still be wrong. A test that starts a program, or that calls no product function, is never reported.

## Run

Run from the repository root.

```sh
./scripts/build-queue.sh .local/toolchain/blood --frozen build reachcheck.main --release -o build/reachcheck
build/reachcheck summary
build/reachcheck gate
```

| Command | Output |
| --- | --- |
| `rows` | TSV of the flagged rows, sorted by Werk file and line: Werk `file:line`, area, key, native file, test, every unreached function that the test calls, and the functions that cause the report |
| `uncertain` | The same for the uncertain rows, with the reason |
| `summary` | Counts of flagged and uncertain rows for each package of Werk |
| `gate` | New rows and stale entries compared with [known.tsv](known.tsv) and [parity-unreached.tsv](../../docs/parity-unreached.tsv) |
| `renew` | `known.tsv` without stale or repeated entries and with current details. It never adds a row |
| `path FUNCTION` | One chain of calls from the function back to a program |
| `compiler FILE` | Functions on which this tool and the compiler disagree |

Exit 1 indicates invalid input. Exit 2 indicates that the gate found a new row, or a stale or repeated entry.

## Programs

[roots.tsv](roots.tsv) lists each program that the build and packaging scripts name. A program with `ships` = `yes` is a root. The check fails if a root no longer exists, if its script no longer names it, or if a script names a program that the list does not have. `desktop.migration.main` is not a root, because no script builds or packages it.

## Known rows

Two lists hold the rows that existed when the gate was added. [parity-unreached.tsv](../../docs/parity-unreached.tsv) has the rows that were examined one by one. [Its statuses](../parityreport/README.md#rows-that-no-program-reaches) explain them. The gate accepts these rows. If it does not report one of them, it prints a note and does not fail, because such a row can have another gap.

`known.tsv` has all the others. A row cannot be in both lists. **An entry is not an approval of the claim.** The gate refuses a flagged row that is not in the list and an entry that is no longer flagged, also if the row is now uncertain, so the list can only shrink. An entry covers the Werk line with its native test. If its functions change, the gate prints a note and does not fail.

| Reason | Meaning |
| --- | --- |
| `done-elsewhere` | A reviewer found a program that has the behavior through other code, which the row's test does not run |
| `not-in-werk` | The programs of Werk do not use the function of this row either. Only its test does |
| `unreached` | A reviewer found no program with the behavior |
| `unchecked` | Nobody has compared the program with the row |

To remove an entry, do one of these and then run `renew`:

- Connect the function to a program.
- Pair the row with a test of the code that the program uses. Keep every assertion of the Werk test.
- Lower the scope to `partial` and state what is missing. First look up the key in `parity/baseline.tsv`.

For a new row, do the same. Do not add it to the list.

## Method

1. Read every Blood file in `apps/` and `packages/`. Remove comments and the text of strings. Keep interpolated code.
2. Link each declaration to the names that it uses. Blood has no imports, so the namespace identifies a function exactly. Local names are not functions.
3. Follow the links from the programs. Test files never supply a link. A layer needs a name in reached code. An `impl` follows its type. A function with `@c_fn` follows its namespace.
4. For each row, collect the product functions that the test calls, directly or through its helpers.
5. Look for a cause: an unreached function that is substantial, which is 13 lines or more with the unreached functions that it calls. A smaller function is a cause only if neither it nor the test calls anything that a program reaches. Without a cause, there is no report.
6. Call the row uncertain in two cases. In all other cases, flag it.
   - The test also calls a substantial function that a program reaches. Then the unreached function can be an instrument: a decoder, a client or a reader that only drives the test or checks the result. A smaller reached function does not count here, because it usually only reads or prepares a value.
   - Each cause is only inside an `if`, `else` or `match` of a test helper. Another test can be the one that needs that branch.

## Limits

- A test that prepares its data with reached code and then checks an unreached function is uncertain, not flagged. The gate does not see a new row of this kind. Read the `uncertain` list for it.
- The tool does not know which function is the subject. It shows the cause, and a person decides.
- A helper that returns early, or that receives a callback, still counts as if all its code outside branches ran.
- The receiver of a method often has no visible type. Then the method counts as reached if any reached code calls that method name and its type is reached. This can hide a row.
- A function counts as reached even if its branch cannot run or only one operating system compiles it. This can hide a row.
- A name that only exists at run time has no link. Native code that calls a function without `@c_fn` is an example. This can report a row by mistake. Check it with `git grep`.
- Helpers in `bw` and accessors below the size limit are not reported when the test also uses reached code.
- Rows with a native test in `tools/` are counted and not checked.

The compiler has an exact graph. It needs a type check of the whole workspace, which took 142 seconds and 3.4 GB on a 16 GB Mac without a warm cache, so the gate does not use it. To audit this tool where that cost is acceptable, pass each root:

```sh
.local/toolchain/blood --frozen lint --dead --entry desktop.main --entry werkcli.main \
  --entry server.main --entry web.main --entry webpanel.main \
  --entry terminalhost.worker.main --entry platform.microphone.main --json > build/dead.json
build/reachcheck compiler build/dead.json
```

`compiler-only` marks a function that this tool wrongly counts as reached. `tool-only` marks one that it wrongly counts as unreached.

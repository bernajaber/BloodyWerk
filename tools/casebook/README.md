# Casebook

Casebook turns a [reviewed Werk declaration](../../parity/scenarios.tsv) into a reading guide and an **incomplete Blood test template**. Use it to find inputs, fixtures, file contents, event order, expected values and error matchers while porting a behavior. It runs no upstream code. A template supplies no evidence of a test run, pass, mapping or parity.

## Try a case

Run at the BloodyWerk repository root with Blood 0.0.25. The package uses the standard library only. These commands put the compiler output and source archive in a private temporary directory. If you already have a clean extraction of the pin, set `src` to that directory and skip the Git steps.

```sh
set -eu
umask 077
work=$(mktemp -d "${TMPDIR:-/tmp}/casebook.XXXXXXXX")
queue="$PWD/scripts/build-queue.sh"
"$queue" ./scripts/bootstrap.sh
blood="$PWD/.local/toolchain/blood"
"$queue" "$blood" --frozen check casebook
"$queue" "$blood" --frozen lint casebook
BLOOD_NO_VERDICT_CACHE=1 "$queue" "$blood" --frozen test casebook
"$queue" "$blood" --frozen build casebook.main -o "$work/casebook"

src="$work/werk"
pin=$(cat upstream/werk.rev)
git init --quiet --bare "$work/werk.git"
git --git-dir="$work/werk.git" fetch --no-tags --depth=1 https://github.com/n8n-io/werk.git "$pin"
test "$(git --git-dir="$work/werk.git" rev-parse FETCH_HEAD)" = "$pin"
test "$(git --git-dir="$work/werk.git" rev-parse "$pin^{tree}")" = "$(cat upstream/tree)"
git --git-dir="$work/werk.git" archive --format=tar --output="$work/pin.tar" "$pin"
mkdir "$src"
tar -xf "$work/pin.tar" -C "$src"

"$work/casebook" summary "$src"
"$work/casebook" extract "$src" --id eec375f4c1bb6932add17bf1 --out "$work/pane"
cat "$work/pane/review.txt"
cat "$work/pane/candidates.blood.in"
```

For this pane-layout case the guide shows two `splitTab` calls followed by `besideChat`. The expected pane order comes directly from the upstream `assert.deepEqual`. The draft contains a line like `assert observed_1 == ["[term]", "[chat]", "web1 [web2]"]`. Implement the layout operations and observe the real Blood rendering independently. Check what the shared `start`, `all` and `drawn` helpers mean before translating the assertion.

Both commands accept one optional exact selector. Omit it for the whole inventory.

```sh
"$work/casebook" summary "$src" --area protocol
"$work/casebook" extract "$src" --path apps/cli/test/args.test.ts --out "$work/cli"
"$work/casebook" extract "$src" --path packages/host/test/event-batcher.test.ts
"$work/casebook" extract "$src" --path packages/host/test/json-file.test.ts
```

`summary` only prints counts. `extract` prints the counts and the location of a new private directory. It defaults to a random name under the system temporary directory. `--out` takes an absolute path with an existing parent. The directory must be new and outside both source trees. Directories use mode `0700` and files use `0600`, subject to the process umask. Review data can include upstream test strings, fake credentials, paths and code fragments. Keep it private, remove it when finished and respect [NOTICE](../../NOTICE) and [LICENSE](../../LICENSE) if reusing excerpts.

## Review files

| File | Use |
|---|---|
| `review.txt` | Read the qualified title, source lines, warnings, helper references, inputs and expectations together. |
| `cases.jsonl` | Process one record per selected inventory row in stable source order. |
| `candidates.blood.in` | Edit selected drafts outside the source tree. The file extension prevents test discovery and the explicit `<IMPLEMENT_FIXTURES_AND_REAL_SUBJECT>` and observation holes make copied drafts fail to compile. |
| `summary.json` | Read extraction counts. This file is written last. Discard the directory if the command fails. |

To inspect just the CLI error actions and matchers, an optional `jq` query is enough.

```sh
jq -c 'select(.site.line == 168) | .steps[] | select(.kind == "error") |
       {line, operation, arguments}' "$work/cli/cases.jsonl"
```

- `revision` and `site` preserve the pin and all seven fields from [caseindex](../caseindex), including the stable ID, Git blob, one-based line, kind and full suite title. `end_line` is the last line of the registration or the last token of a fixture. No timestamp or absolute checkout path enters the files.
- `context` lists directly referenced enclosing definitions and visible hooks as leads. Long function bodies and hooks can be represented by location alone. `steps` lists body observations in lexical order. The one-based `line` and `end_line` are inclusive. Byte offsets `offset` and `end_offset` refer to the exact file and use a zero-based half-open interval. An outer call precedes its arguments. `within` identifies nested calls in assertion operands.
- Each step has a `kind`, an `operation` and ordered `arguments`. Roles distinguish actual values, expected values, actions, matchers, messages, file paths, data, event arguments, initializers and loop tables. Simple assignments retain the target. Explicit `throw` steps describe source behavior separately from `error` assertions. A string second argument to `assert.throws` is a diagnostic message. It is unsafe to treat it as the expected error text.
- `source` is the original argument spelling between its first and last tokens. Only `form: "literal"` supplies a decoded JSON `value`. Other forms are `undefined`, `regex`, `template` and `expression`. They carry `value: null` as a placeholder. A literal null is distinguished by its form. Regex delimiters, escaping and flags remain intact. `event_type` is a literal tag found in a recognized event argument.
- `disposition` is `candidate` only for an ordinary indexed test with an independent-looking direct check and no recognized blocker. `manual` includes unresolved callbacks, ambiguous lines, unsupported calls to the assertion API, repeated operands, helper-only checks and parents with only subtests. `skip`, `dynamic` and `fixture` retain their inventory status and never produce templates.

Port the real setup, calls, event order, failure paths and cleanup into the target package. Replace every hole and check all conditions against the pinned source, including shared hooks and helpers. Choose the appropriate Blood types for absent values, structured data and errors. A `PORT_EXPECTED_JSON` hole contains independent expected data to translate into the target type. Regex holes include the original JavaScript delimiters and flags. Preserve regex semantics and distinguish equality, identity, truthiness and partial matching. Give the finished test a descriptive name and run it against the implementation. Review any parity mapping separately. Casebook never writes to a native package, the index, pair tables, evidence or baselines.

## Measured extraction

Blood 0.0.25 read all 527 indexed test blobs at `81ba23b4a2e256d3b30e9b628ad0676ee753e8ae`. The four output files matched byte for byte across two runs. The 4,132 JSON records preserve the reviewed row order, including nine fixture files. The following counts are **declarations**, with fixture-only files excluded. Each middle column counts sites with at least one occurrence, so columns overlap.

| Selection | Declarations | Direct check | Literal input | Literal expectation | Error check | File operation | Event call | Drafts |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `apps/desktop/test/pane-layout.test.ts` | 40 | 39 | 40 | 32 | 0 | 0 | 0 | 39 |
| `protocol` area | 79 | 79 | 73 | 64 | 11 | 0 | 4 | 79 |
| `cli` area | 67 | 67 | 65 | 49 | 6 | 26 | 2 | 66 |
| `host` area | 790 | 787 | 771 | 658 | 145 | 260 | 52 | 760 |
| Whole pin | 4,123 | 4,108 | 3,967 | 3,484 | 492 | 831 | 403 | 4,015 |

The tool found 19,279 direct checks, including 910 error checks, plus 2,476 file operations and 841 event calls. It found 12,143 literal expectations. Another 1,131 declarations contain regex expectations, which can overlap with literal ones. The literal-input count includes call arguments, local fixture and assignment values, file data and paths, event arguments and loop tables. These are syntactic leads, including setup and cleanup. The tool excludes nested calls on the expected, matcher and message sides of direct assertions from that count.

Of 4,035 ordinary registrations, 20 stayed manual. For example, the divider case at `pane-layout.test.ts` line 498 checks floating-point results through a shared `near` helper. Casebook shows that helper and its calls without assuming a tolerance or generating a passing substitute. The other 54 skip-marked and 34 dynamic registrations in the full inventory also have no drafts. None of these counts measures runtime coverage.

For spot checks, compare `schema.test.ts` line 38 in the protocol area for the mixed string/boolean tuple, `args.test.ts` line 168 for the four invalid CLI inputs and matchers, `json-file.test.ts` line 29 for the broken JSON write and `event-batcher.test.ts` line 48 for six ordered pushes and the expected batches.

## Trust and limits

The repository's [pin](../../upstream/werk.rev), file manifest and scenario table must match the [caseindex snapshot](../caseindex/snapshot.tsv). Casebook consumes the reviewed identities and locations without regenerating them. It recomputes every indexed Git blob from the bytes read, even for a single selected ID. It checks the test inputs it consumes. Use the Git tree check above for the complete archive. A missing file, edited helper, unsafe path, link beneath the archive root, non-regular file, invalid selected source, lexical failure or empty selection fails the command. No review directory is created until extraction completes.

The scanner understands the Node test styles used at this pin. It balances groups and skips comments, strings, regexes and nested template substitutions. It separates child registrations from parent bodies. It decodes a conservative JSON-compatible subset of JavaScript literals, including escapes, numeric separators, byte notation and simple `as const`, `as never` and `as unknown` casts. Unresolved spreads, shorthand properties, substitutions, calls and identifiers remain source expressions.

There is no module loading, JavaScript evaluation, type checking, control-flow execution or transitive helper expansion. Inspect shadowing, conditional checks, callbacks, dynamic imports, complex generics, new assertion libraries and JSX by hand. Calls are identified from simple member chains. Direct checks use static `node:assert/strict` imports. File operations use static `node:fs` and `node:fs/promises` imports. Event and timing detection uses names and argument shapes. An event step does not prove delivery, and a call argument can belong to setup, cleanup or a callback that never runs.

Limits are 32,000,000 bytes per repository input, 4 MiB per source and 64 MiB of indexed source in total. The scanner allows 262,144 tokens per segment and 96 levels of grouped syntax. Data nesting beyond 32 levels stays symbolic. Rendered review content is limited to 256 MiB. Narrow the selection for large reviews.

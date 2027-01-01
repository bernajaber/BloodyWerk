# scriptkit

This package ports the useful local workflows in Werk's
`packages/core/src/control/capabilities/tools/run-script.ts` and
`packages/core/src/control/capabilities/history-tool.ts`. It uses the Blood
standard library and the workspace packages `bw` and `sandbox`. The empty
`Ffi` declaration and sandbox dependency permission enable the standard
library's `std.os.Libc` service. Windows edits share the sandbox's
[NTFS publication helper](../winfiles/README.md).

## Host interface

- `definitions(policy, review, commands = false) -> str` returns an OpenAI
  Chat Completions tools array containing `run_script`. In script mode,
  `history.*` supplies history access. An unknown policy yields `[]`.
- `execute(input, root, cwd, thread, events, policy, review) -> str` needs
  `std.sys.Fs`, `std.os.Libc`, `std.sys.Clock`, `std.sys.Process`,
  `std.sys.Random` and `sandbox.FileSystem`. Pass a JSON object with `title` and `script`. Werk's
  original `code` field is also accepted in place of `script`. The optional
  `timeout_ms` ranges from 1,000 to 300,000 and defaults to 120,000.
- `execute_in_session(session, input, root, cwd, thread, events, policy, review)`
  shares a bounded JSON object across calls in a live run. Create a handle
  with `session_state()` and use `defer session.close()`. The host creates a
  separate handle for every run, including child agents. A resumed run
  starts fresh. The one-shot `execute` interface always starts fresh.
- `execute_with_catalog` and `execute_in_session_with_catalog` pass evaluated namespace,
  tool, arguments and call order to a synchronous host callback. A callback
  can return a JSON value, bounded images, a denial or a suspension. The host
  checks the current account, policy and advertised tools for each call.
- `execute_with_commands` also sends typed command requests through the host
  callback. The host enables these explicitly with `definitions(policy, review, true)`.
  A catalog namespace cannot request the same authority by name.
- `history(input, events) -> str` is pure. These entry points take the
  current conversation's `CoreEvent[]` as JSON in `events`. Only the host
  chooses that event stream, the thread ID, project directory, app state
  root, policy, and review flag.

The operations return `bw.ok({summary, output, meta})` or `bw.err(message)`.
For scripts, `output` is a JSON **string** carrying the explicit `result`,
optional `logs` and `failedEdits`, and `meta.calls` and `meta.durationMs`.
No return or a return of `undefined` omits the result field. A timeout
returns `timedOut`, `timeoutMs`, logs and timing. Uncaught errors include
source line and column, earlier logs and any paths already changed.

The outer `meta` carries `scriptSteps`, search signatures, file edits,
spill information and a conservative `readOnly` marker. A sole unchanged
file read with no logs adds `scriptRead` with path, first line and SHA-256
of the returned UTF-8 text. Only list and search traces include samples of
successful file operations. Reading a file does not copy its body to a trace.

## Example

The following script reads JSONL records, filters them and returns a total.
The intermediate rows stay inside the interpreter.

```js
const paths = await fs.list('data', '*.jsonl');
const docs = await Promise.all(paths.map(path => fs.read(path)));
const rows = docs.flatMap(doc => doc.split(/\r?\n/).filter(Boolean).map(JSON.parse));
const paid = rows.filter(row => row.status === 'paid');
log('files', paths.length);
return { count: paid.length, total: paid.reduce((n, row) => n + Number(row.amount), 0) };
```

## Script language

The lexer and precedence parser build a bounded tree before any file call.
The interpreter walks that tree directly. Values are JSON data with an
internal marker for `undefined`. Locals are scoped to one invocation.
Use `state.name` or `state[key]` to save a JSON value for a later invocation
on the same handle. Assigning `undefined` removes a field. A script can also
declare a local named `state`. It hides the saved object in its whole block,
so a use before the declaration is an error. A field of a local cannot be
assigned, and a local never changes the saved object.
State stays in memory and is limited to 256 KiB, 512 fields and 256 bytes per field name.
Uncaught errors and timeouts discard the invocation's state changes.
A field of a result can also be assigned, as in `rec.input.sql = 'x'`, when
`rec` is a `const` in the same block that holds the direct result of an
awaited `fs.*`, `history.*` or `call(...)`, of `JSON.parse` or of
`structuredClone`. Before the update the script may only assign literals to
other fields of it. Values are copies, so other forms could hide a change that
JavaScript shows through a second name. These fail before the script starts:

- an update of data that another name was given earlier, or of a `let`
- an update whose value or key passes the updated name on, as in
  `row.i = rows.push(row)`. Reading a member, as in `row.n = row.items.length`,
  is accepted, but not as the argument of a call, as in
  `row.text = await fs.read(row.path)`. A `const` that reads `row` before the
  update is refused too. Take the path from the original data, then declare
  `const row = structuredClone(data)` and update that copy
- an object or array literal that holds anything but literals and new results

The assigned value must be text, a number, a boolean, `null`, a literal or a
new result of the calls above. An object or array that comes from a name, as in
`row.tags = tags`, is found only when the update runs. It then stops the script,
after any earlier operation. Use `structuredClone(tags)` instead.

Assigning `undefined` removes the key from a result too, where JavaScript keeps
it with the value `undefined`. An array item becomes `null`. A whole number
names the same field as its JavaScript spelling, so `row[1.0]` is `row['1']`.
An update refuses other numbers that have no known spelling, and a new numeric
key on an object, because JavaScript would list it first. The host's own data
never changes.

Changing the account root, project directory, thread or review flag clears
the `state` object. An empty thread ID also clears it on each call. A new approval
policy clears it too, unless the host calls `follow_policy`. That call keeps
the state, the commands and the background scripts of the session. After
`ask_host_policy`, each edit and command first asks the host for the policy.

```text
body       = statement*
statement  = block | declaration | expression | return [expression]
           | if (expression) statement [else statement]
           | while (expression) statement
           | for (declaration of expression) statement
           | for (init ; test ; update) statement
           | break | continue | throw expression
           | try block catch [(name)] block
block      = { statement* }
declaration= (const | let) binding [= expression] (, binding [= expression])*
binding    = name | array pattern | object pattern
callback   = [async] (name | (bindings)) => (expression | block)
```

Use semicolons or line breaks between statements. Expressions include
single- and double-quoted strings, template interpolation, decimal numbers,
booleans, `null`, arrays, objects, object shorthand, spread, member access,
optional access, indexing, `await`, `typeof`, unary `! + -`, arithmetic
`+ - * / % **`, comparisons, `&& || ??`, ternaries and local assignment
including compound arithmetic assignment and postfix `++ --`.

- Use inline arrows for `map`, `flatMap`, `filter`, `find`, `findIndex`,
  `some`, `every`, `forEach`, `sort` and `reduce`. Direct callbacks are
  limited to `Boolean`, `Number`, `String`, `JSON.parse`, `JSON.stringify` and
  `fs.read`. Arrays support `at`, `slice`, `includes`, `indexOf`, `join`,
  `concat`, single-level `flat`, `reverse` and local `push`.
- String operations include case conversion, trimming, `at`, `charAt`,
  `slice`, `substring`, `startsWith`, `endsWith`, `includes`, `indexOf`,
  `repeat`, literal `replace` and `replaceAll`. `split` accepts strings or
  `/\n/`, `/\r?\n/` and `/\s+/`. Regex `test` and history search use the
  sandbox's bounded regular expression implementation.
- `Number.NaN` as `limit`, `tail` or `offset` selects the default page size
  when the options object is written directly as an argument of `history.*`.
  Storing it in any other object, an array, `state` or a field fails, and so
  does arithmetic with it. A script that returns it, in the foreground or the
  background, returns `null`. `Object.getPrototypeOf` returns `null` for `fs`, `history`,
  `state`, `bg` and `console` and rejects other values.
- Other helpers include `JSON.parse/stringify`, `Object.keys/values/entries`,
  `Array.from/isArray`, finite numeric conversions, `parseInt`,
  `parseFloat`, `toFixed`, basic `Math` operations, `log` and
  `console.log/warn/error`. Use `throw Error(message)`, `try/catch` or
  `await fs.read(path).catch(() => null)` for recoverable failures.
  A script can also catch a policy denial, as in Werk. The denied operation
  does not run, and each later operation gets its own check. An interpreter
  budget failure or a host suspension stops evaluation and cannot be caught.

## File capabilities

File helpers use fixed sandbox operations with `approved=false`.
The host controls the workspace, approvals and process lifetime.

- `fs.list(dir?, glob?)` returns sorted workspace-relative filenames.
  Additional pages are read internally up to 16 pages per list, 64 extra
  pages per invocation, and the array and data budgets.
- `fs.read(path, {offset?, limit?, lineNumbers?}?)` preserves UTF-8 text
  including a final newline. Offsets are one-based. Explicit offsets and
  limits are floored and clamped to at least one. For clipped previews the
  raw sandbox read uses the same workspace boundary.
- `fs.search(pattern, dir?, {glob?, ignoreCase?, literal?, maxResults?,
  filesOnly?}?)` returns structured `{path, line, text}` matches or a list
  of paths. The directory defaults to `.`. Limits and truncation follow
  the sandbox. Review enforces 200 lines per read and 30 matches per search.
- An interactive local turn under `ask` may submit `fs.write(path, text)`
  as its first tool operation. The host displays the complete text, up to
  8192 bytes, and waits for explicit approval. Use a relative path in an
  existing folder. The host rechecks the requested path, original file
  state and saved permissions on replay. A steering message leaves this
  approval open. Standalone scripts and background jobs cannot request it.
- The `yolo` policy with review disabled permits `fs.write(path, text)`,
  `fs.edit(path, old, replacement, {replaceAll?}?)`,
  `fs.multiEdit(path, edits)` and `fs.batchEdit([{path, edits}])`.
  Edits accept camelCase or snake_case keys. Each multi-edit is atomic for
  one file. A batch can report partial success. For other edits under `ask`
  or `auto`, use a direct file tool. `read-only` and review reject writes.

## Sandboxed commands

Use `await sh(['cat', 'file name'], {cwd: 'sub', timeoutMs: 5000})` or
`await sh('cat data')` in a local turn that offers both `run_script` and
`run_command`. The result includes `ok`, `exitCode` and clean combined
output. A nonzero exit returns a value with `ok: false`. The interpreter
receives up to 1 MiB of captured bytes. Exceeding that cap stops the child
and marks the result `truncated`. The trace keeps the command subject, exit
code and a bounded sample of the output.

The host checks the live saved rules and exact command and folder before
using the sandbox's fixed utility launcher. The ordinary interactive
approval flow applies to gated actions. A prior mutation prevents replay.
Literal vectors preserve empty arguments, quotes, dollar signs and backticks.
Only data words of `echo` and `printf` accept literal line feeds. Shell
syntax, interpreters, project tools and Git remain unavailable through
`sh`. Review, read-only, child, bot, unattended, server, assigned and
ephemeral turns have no scripted command access. Windows has no utility
launcher. The one-shot and catalog-only interfaces also refuse `sh`.

## Commands in a live turn

A timed inspection or `sleep` can return `{ok:false,running:true,job,exitCode:null,output}`.
It remains supervised in the same turn. Check `running` before using the
output. The active IDs also appear in `backgroundJobs` on successful,
oversized and timed-out script results, and in error text after a throw.

A direct `run_command` inspection or sleep can also continue as a job in
an eligible local turn. It uses the same approval and sandbox rules. A
message waiting before launch gives a slow utility up to 1.5 seconds in
the foreground if a slot is free. A message arriving after launch leaves
the foreground deadline in effect. A completed utility keeps its normal
status footer and output capture. A handoff gives the job ID and up to
32,000 bytes of initial output. Use the following operations inside
`run_script` during that turn.

- `bg.list()` lists active commands and retained background scripts.
  `bg.status(id)` peeks at a bounded command tail or a script result.
- `await bg.wait(id, ms?)` waits up to the remaining script budget and
  returns output since the previous read. A live read advances only over
  complete lines. The final read also includes the last unterminated line.
  A user message wakes the first wait. Foreground `sh` continues until it
  finishes or reaches its deadline.
- `bg.stop(id)` stops a job in this session. `stoppedBy` distinguishes an
  agent stop from a user stop. Only the host can submit a user stop.

Detached commands publish complete lines of progress and a final chunk
up to a total of 32,000 bytes and 32 events per job. Publishing leaves
the script's read position unchanged. The normal capture limit still
applies to the complete result.

The host supervises up to four detached commands and eight foreground
commands. `Promise.all` can overlap independent inspections or sleeps in
an array of direct calls or a simple `.map` expression. Results and traces
keep input order. Other expressions execute in order. File-changing
commands always finish in the foreground or stop at the deadline. When
all four slots are occupied, a further timeout stops the child and returns
`timedOut` and a recovery hint. No shell interpreter or project tool is
started by these APIs.

Every child ends on turn completion, cancellation, an approval pause or
session closure. A settings or workspace change drops the live registry.
There is no cross-turn job handle or durable background log. The host
supports the literal delay `await new Promise(r => setTimeout(r, 100))`
without evaluating an arbitrary callback.

## Background scripts

In an eligible local turn, set `background: true` on a `run_script` request
to receive a `scriptId`. A later foreground script in that turn can call
`await bg.wait(scriptId, 5000)`, `bg.status(scriptId)` or `bg.stop(scriptId)`.
The host advances statements between foreground steps and while waiting
on supervised commands, timers and other scripts. A blocking model or tool
call can delay the next step. The elapsed time still counts toward the
script deadline.

A background script can use simple local declarations, expressions,
`log`, `return` and `throw`. Only top-level `sh`, `bg.wait` and literal promise
timers can suspend. Each command goes through a fresh permission check.
Only an inspection or sleep that can run without a new approval can start.
Requests for `fs.*`, history, session state, catalog tools, nested commands
and arbitrary callbacks are refused. The name `state` is accepted only
when the script declares it as a top-level local. A foreground wait can
wake on a user message. A background script waiting on another script keeps waiting.

The turn retains up to twelve script records with up to four running.
Each script has an 8 MiB data budget and a 256 KiB result limit. Status
includes the last 50 retained log entries and any detached commands still
running. Stopping the script closes its current command. Already detached
commands remain available for an explicit stop. Closing the turn clears
all scripts, logs and commands.

## Catalog calls and approvals

Use `await call("demo", "list", {page: 1})` or `await demo.list({page: 1})`.
The one-shot interface without a catalog denies both forms. A local variable
that shadows a namespace stays local. The host recognizes the application’s
legacy `loop` aliases and verifies that the canonical tool is available.

Interactive approval suspends the outer tool. Approval resumes by evaluating
the script again with a fresh state object. The host checks the exact script,
ordered sequence of prior reads and results, arguments, approval event and
active connection before dispatch. An earlier file edit or catalog mutation
prevents replay. Changed inputs and repeated approvals fail closed. A read-only
turn cannot create a write approval. Background, bot and assigned connections
cannot use the interactive MCP write path.

`fs.readImage` and catalog images use bounded image parts outside the JSON
result. The host validates the image signature, media type, canonical base64,
maximum of eight parts and 5,000,000 encoded bytes in total. The model receives
typed image parts. Tool event metadata does not include the encoded data.

## History

The standalone tool accepts `{}` to list turns, `turn` for one turn,
`toolCallId` for a call with its result, or `search` / `query` for
newest-first regular expression search. `offset` is a zero-based turn offset
when listing and a Unicode scalar offset when reading. Long reads include a
continuation after 30,000 scalars. Large tool results collapse by default.
Use `include_tool_results` or `includeToolResults` to expand them.

Within scripts, `history.list({turn?, offset?, limit?, tail?, tool?})`
returns a turn list or the steps of one turn. Parallel calls share a step.
`history.search(pattern, {role?, tool?, limit?, newestFirst?, includeCurrentTurn?})`
returns structured hits. String patterns ignore case. Regex literals honor
`i`. By default, multi-turn searches exclude the active tail after the latest
mid-turn resume marker. `history.read({turn, steps?, includeToolResults?})`
returns rendered text. Steps can be one number or an inclusive pair in
either order. `history.read(id)` and `history.read({toolCallId})` return a
record with the original input and output where available.

Only visible user and assistant text and paired tool events are projected.
Streaming fragments are combined, explicit finished output takes precedence
over chunks, and withdrawn turns are removed. The host supplies the events.
A foreground conversation may use an explicit `threadId` with `history.list`,
`history.read` or `history.search` when project history is enabled. The host
checks that the requested thread is idle and visible in the same local
workspace group. A missing, inaccessible or moved thread fails closed.

When the script catalog advertises `mem`, use `mem.query({sql})` for a
read-only local search and `mem.read_history({thread_id, turn})` to verify
the source. The host rechecks the live lease and group membership on each
read. A separate connector named `mem` retains its own grant and cannot
read this projection. See the [memory query limits](../knowledge/README.md).

## Bounds and differences from upstream

| Resource | Limit |
| --- | --- |
| Script input | 512 KiB encoded, 65,536 bytes of source, 8,192 tokens including end |
| Evaluation | 48 syntax levels, 80 evaluation levels, 100,000 steps, 512 locals |
| Values | 4 MiB per encoded value, 64 MiB cumulative data budget, 16,384 items per materialized array |
| Calls | 300 capability calls, 256 ordinary arguments, 64 trace entries |
| Samples and logs | 256-byte subjects, 2,000 bytes per trace sample, 12,000 bytes total, 200 logs up to 256 KiB |
| History | 16 MiB, 100,000 events, 250,000 searchable lines, 200 script hits |
| Inline output | 24,000 UTF-8 bytes |
| File edit metadata | 1 MiB and 1,000 records |

The data budget counts intermediate expressions and callback results even
when they are discarded. The array limit applies when building an array
or extracting its elements. A larger array embedded in parsed JSON can
pass through as encoded data within the byte limits.

Oversized output produces a JSON preview with `truncated` and `spill.path`.
Full payloads up to 4 MiB are saved atomically with `bw.save` under private
directories in `root/.bw-sandbox-scriptkit/<scope>/<uuid>.json`. The scope
binds the thread and workspace. Use `fs.read` or `fs.search` on the exact
returned path. Supplying an empty state root disables persistence for
ephemeral use. Unavailable storage produces `spillError` alongside the
preview. The caller manages retention.

Outside the independent command groups above, expressions evaluate in
deterministic order. Deadlines are
cooperative between interpreter steps and sandbox operations. A blocking
sandbox operation can finish after the script's deadline. Values have
copy semantics, Unicode scalar indexing, finite numeric arithmetic and no
prototype chain. This subset omits the host JavaScript VM, arbitrary
functions, TypeScript annotations, dynamic imports, durable session state,
unregistered namespaces, arbitrary shell commands, persistent background scripts
and cross-thread loading. Unsupported calls fail explicitly.

## Verification

Run these commands at the repository root. Filesystem tests use disposable
`std.r#test.TempDir` fixtures. The timeout test drives Blood's test clock.

```sh
export PATH="$PWD/.local/toolchain:$PATH"
./scripts/build-queue.sh blood --frozen check packages/scriptkit packages/host
./scripts/build-queue.sh blood --frozen lint packages/scriptkit
BLOOD_NO_VERDICT_CACHE=1 ./scripts/build-queue.sh ./scripts/test-native.sh --engine native packages/scriptkit packages/host/script_*tests.blood
```

The tests adapt cases from Werk's `packages/core/test/tools/run-script.test.ts`,
`packages/core/test/session/memory.test.ts` and
`packages/core/test/memory/unified-search-history.test.ts`.

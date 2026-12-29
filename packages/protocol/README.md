# Protocol

Blood 0.0.25 port of `@n8n-werk/protocol` at `81ba23b4a2e256d3b30e9b628ad0676ee753e8ae`. Add `Dep { name: "protocol" }` and use the `protocol` namespace. The only workspace dependency is `bw`. The library and its tests run entirely in Blood without generated files at build time, JavaScript, network access or persistent state.

## Host boundary

| Public function | Result |
| --- | --- |
| `names() -> Vec<str>` | All 389 upstream invoke names in declaration order. The host determines which it implements. |
| `pushes() -> Vec<str>` | All 56 push names in wire spelling, such as `workspaceChanged`. |
| `channel(name: str) -> str` | Case-sensitive Electron channel for either list, or `""` if unknown. |
| `validate(name: str, args: str) -> str` | An empty string for a valid upstream argument array **or an unknown method**. Otherwise a diagnostic naming the method and the failing argument or constraint. |
| `parse_args(name: str, args: str) -> Result<str, str>` | Validated, normalized wire JSON. Unknown methods return `.Err`. |
| `schema_names() -> Vec<str>` | All 289 named Zod exports. |
| `validate_schema(name: str, raw: str) -> str` | Check a single JSON value. Unknown schemas and invalid values return a diagnostic. |
| `validate_file_diff(args: str) -> str` | Same checks and diagnostics as `validate("getFileDiff", args)`, with only the relevant rules linked. |
| `validate_interview_request(args: str) -> str` | Same checks and diagnostics as `validate("requestInterview", args)`, with only the relevant rules linked. |
| `validate_project_icon_input(raw: str) -> str` | Same checks and diagnostics as `validate_schema("ProjectIconInput", raw)`, with only the relevant rules linked. |
| `parse_schema(name: str, raw: str) -> Result<str, str>` | The normalized JSON value or an error. |

The desktop uses the named validation functions above. Generic lookups can pull entire protocol catalogs into the launcher. To add another desktop input, share its rule and every referenced schema in `desktop_inputs.blood` and compare its diagnostics with the public lookup.

```blood
assert protocol.channel("newThread") == "thread:new"
assert protocol.validate("newThread", r#"["p"]"#) == ""
assert protocol.validate("newThread", r#"["p",null,"local"]"#) == ""
assert protocol.validate("pinThread", r#"["t",1]"#) != ""
assert protocol.validate_schema("Place", r#"{"projectId":"p","worktreeId":null}"#) == ""
```

Pass one complete JSON array, even for zero arguments (`[]`). Omit trailing optional arguments. An explicit `null` requires a nullable slot. Checking leaves the original JSON unchanged. Use the parse functions to apply defaults, case conversion, whitespace trimming, display clipping and object projection. Strict objects reject extras, ordinary objects strip them on parse, and loose objects retain them. The host must recognize and authorize each operation independently, including its own extensions. The caller supplies transport I/O and storage.

Use `encode_bytes` and `decode_bytes` for a byte array and `encode_wire` and `decode_wire` for a recursive `WireValue`. Only an object with the single string property `"$bytes"` is a binary tag. For example, `{"$bytes":"AAH/"}` represents 0, 1 and 255. Attachments have a 20 MiB limit. `refuse_client_version` returns an empty string for accepted versions. The header is `x-n8n-loop-api` and the current and minimum versions are both 2.

## Source map

Upstream paths below are relative to `packages/protocol/src`. Public helper names use snake case. Dynamic objects, arrays and envelopes are JSON strings unless the signature names a Blood type. Compound constants use the `_JSON` suffix.

| Upstream | Blood files and use |
| --- | --- |
| `host-api/ipc-channels.ts`, `capabilities.ts` and `ipc.ts` | `channels.blood`, `helpers.blood` and `invokes.blood` map names, capabilities, cloud terminal placement and argument tuples. |
| `host-api/inputs.ts`, `schema.ts` and Zod definitions throughout the package | `rules.blood`, `schemas.blood`, `validate.blood`, `formats.blood` and `refinements.blood` express typed shapes, format checks and cross-field constraints. `text.blood`, `unicode*.blood`, `urls.blood` and `domain_ranges.blood` handle lengths, case, normalization and URL rules. |
| `host-api/wire.ts`, `errors.ts`, `claude-cli-problems.ts`, `port-rpc.ts` and `http-transport.ts` | `wire.blood`, `errors.blood`, `rpc.blood` and `http.blood` cover wire encoding, host error trailers, request correlation, HTTP bodies and responses, and server-sent events. |
| `host-api/workspace-delta.ts` | `workspace.blood` implements `diff_workspace`, `apply_workspace_delta`, `WorkspaceMirror` and `WorkspaceClient`. |
| `constants/*`, module constants, `host-api/lucide-icon-names.ts` and `vim-keymap.ts` | `constants.blood`, `catalog.blood`, `icon_names.blood` and `helpers.blood` expose routes, defaults, limits, catalog data and keymaps. |
| `host-api/views.ts`, project icons, previews and artifacts | `views.blood`, `icons.blood`, `preview.blood`, `link_preview.blood` and `helpers.blood` cover all 21 components and three actions, icon lookup, file views, preview URLs and links. |
| Bots, schedules, triggers, approvals, memory, questions, MCP and UI text | `bot_share.blood`, `schedule.blood`, `triggers.blood`, `permissions.blood`, `memory.blood`, `questions.blood`, `mcp.blood`, `commands.blood`, `messages.blood`, `proposals.blood` and `digest.blood` contain the domain helpers. |

The schema table uses named references so a lookup builds only the rules it visits. `Field` keeps optionality, nullability, string literals and JSON defaults separate. `Rule` distinguishes tuples, arrays, records, tagged unions and object modes. `Format` and `Extra` select scalar and cross-field checks. The catalog tests walk all 993 reachable schema nodes, including anonymous nodes, view props, action params and the internal portable bot schema. Four internal nodes describe optional native script metadata on tool results. The pinned list of 289 named upstream exports stays unchanged.

## Using the helpers

- The desktop MCP listener and `channel("mcpInstallRequested")` share `MCP_INSTALL_REQUESTED_CHANNEL`.
- Compact history uses `describe_schedule`. The formatter, `next_run_at` and `parse_schema("Schedule", raw)` share the schedule rules, normalization and diagnostics.
- `RpcPeer.new()` creates an in-memory peer. Send the JSON from `begin`, `reply` or `push` over the caller's transport. Feed incoming frames to `receive`. Pass request events to `handle` for typed arguments, including byte arrays. A handler returning `.Pending` can later use `answer` with the original request ID. `close` cancels outstanding requests once.
- `HttpHostEndpoint.call_request` and `events_request` prepare the URL, method, headers and body. Use `.None` for omitted arguments and `.Some(.Null)` for explicit null. `call_remote_host` takes a fetch function and a callback for expired sessions or outdated clients. `http_body` and `http_response` remain available for JSON envelopes.
- Feed text or bytes to `SseDecoder` for push framing. For reconnect handling, drive `EventStream` with `start`, `response`, `feed`, `dropped`, `tick` and `stop`. Pass monotonic milliseconds and act on `SseAction` for connects, retries, expired sessions and outdated clients.
- `diff_workspace` returns `.Ok(.None)` for no change. `apply_workspace_delta` returns JSON. To retain row identity, use `apply_workspace_view` and keep the workspace and delta alive. Each row borrows a cursor from one input. Retained rows expose their previous position as `original_index`.
- `WorkspaceMirror.receive` accepts a snapshot, delta or ordered batch and reports gaps. `WorkspaceClient` coalesces fetches and requests a fresh snapshot once if incremental recovery fails. Execute the requested fetch in the caller. Use `complete` to notify each waiter in registration order or `fetched` and `failed` to handle delivery yourself.
- `check_view` returns JSON with `ok` and either a defaulted `spec` or a `problems` array. `parse_bot_share` reads current and legacy shares into a draft with review warnings. `export_bot_share` keeps only portable fields and excludes machine-local permissions and subscriptions.
- Schedule calculations take epoch milliseconds and use `std.sys.Clock` for local offsets, including daylight saving gaps and overlaps. Random icon, shape and face selection use `std.sys.Random`. Other protocol operations require no system services.

## Verification

Run the isolated package checks from the repository root.

```sh
./scripts/bootstrap.sh
export PATH="$PWD/.local/toolchain:$PATH"
blood pkg fetch
blood --frozen check packages/protocol packages/bw
blood --frozen lint packages/protocol packages/bw
blood --frozen test packages/protocol packages/bw
```

The [protocol pairs](../../parity/pairs/protocol.tsv) map all 79 registrations in the 15 pinned test files to distinct Blood tests. Run just those cases with `blood --frozen test packages/protocol/parity_*_tests.blood`. The reference suite passed unchanged under Node 24 with Zod 4.6.5. The tests use synthetic inputs and in-memory transports.

The native fixtures cover every invoke and named schema with reference-derived examples, including omitted fields, extended inputs, normalized results, invalid values and tuple arity. Focused tests cover length and number boundaries, enums, type errors, wire bytes, cross-field constraints, transports and domain helpers.

During the port, an offline comparison used the pinned TypeScript sources, `@json-render` 0.23.2 and cached Zod 4.6.7. The upstream lock pins 4.6.5 and the manifest allows `^4.6.5`. All 79 upstream tests passed in that environment. The following comparisons matched the observed outcomes and successful parsed values.

- 1,355 minimal and extended examples and 43,854 mutations, including 322 union branch examples.
- 118 distinct inputs recorded from the upstream tests, covering 31 invoke tuples and 87 schema inputs.
- 4,843 URL, email and UUID examples, and 5,124 view examples. Blood also returned diagnostics for 46 malformed views where upstream threw.
- 11,375 cases across 46 helpers, 580 workspace diff and apply pairs, and 1,069 bot-share inputs. For rejected shares the comparison checked rejection, allowing the error wording to differ.
- Unicode normalization and lowercase mapping for all 1,112,064 scalar values and 2,000 mixed strings.

Separate native boundary checks accepted 20,971,520 attachment bytes and 5,242,880 file characters, then rejected one extra byte or character. The large buffers and comparison harness are development-only and are unnecessary for the native tests.

## Compatibility limits

- The boundary is JSON. Omitted values stand in for JavaScript `undefined`. Replies without a value become `null`. Removing a top-level workspace field outside a row collection requires a full snapshot because a delta cannot encode `undefined`.
- Blood rejects duplicate decoded keys, non-finite numbers, malformed binary tags, NUL in selected paths and JSON beyond the standard parser's nesting limit. Unicode strings cannot contain lone UTF-16 surrogates. String constraints count code points in the tested Zod runtime. Display clipping and compact scratchpad budgets count UTF-16 units.
- Diagnostics indicate the failed constraint and may differ from Zod's wording and issue count. Locale-sensitive case mapping, uncommon internationalized host names and time zone data may differ across runtimes. Schedule labels use English and timestamps must fit Blood's signed nanosecond clock range, roughly 1677–2262.
- The caller owns authentication, sockets, timers, event delivery, desktop structured cloning and host dispatch. TypeScript-only return types and push payload interfaces have no general runtime validator. Named upstream schemas remain available when a payload has one.

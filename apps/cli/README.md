# BloodyWerk command line

The `werkcli` package builds the native `werk` executable. The executable links the Blood host directly and can run without the desktop app. Use Blood 0.0.25 from the repository root.

```sh
blood build werkcli.main --release -o ./werk
./werk --help
./werk --version
./werk rpc methods
```

## Use a project

Running `./werk` in a terminal opens chat. Type `/help` for commands, `/memory` to review pending memory changes, and `/exit` or Ctrl-D to leave. Use `./werk threads` to see the twenty most recent visible threads for the closest enclosing project. Add `--all` to include all visible threads across projects. `./werk resume ID` replays the last three turns and opens any outstanding approval. Closing the input before answering leaves that approval pending.

```sh
./werk settings
./werk settings set policy ask
./werk threads --all --output json
./werk bots
./werk mcp
./werk mcp set-secret MY_MCP_TOKEN
```

`mcp add NAME URL` registers a remote server. Use `mcp add NAME /absolute/command -- ARG ...` for a local server. Register only trusted commands. `mcp sign-in NAME` requests OAuth through the host. `mcp set-secret NAME` requires a terminal for hidden input and a working OS keyring. It sends the secret only to the credential operation. Keep secrets out of command arguments and prompts.

`login`, `login --server URL`, `login claude`, `login chatgpt` and `logout` use the account or subscription setup supplied by the host. Live sign-in depends on the selected server, its client registration and the machine's credential services. The offline tests do not sign in to a personal account.

On a supported terminal the message prompt offers arrow-key editing, Home and End, Up and Down to recall messages, and bracketed paste. Ctrl-C clears the prompt or asks a running turn to stop. Press it again at the prompt to leave. Message history lives only for this chat and is limited to 100 entries and 128 KiB. Card answers and hidden credential prompts stay out of it. On a redirected terminal, `TERM=dumb` or a system without pollable terminal input the CLI uses plain line input.

## Run one turn

Supply `-p`, a positional prompt, or UTF-8 text on stdin. A one-turn invocation can persist its conversation. Use `--one-shot` to skip automatic follow-up work. `--ephemeral` implies `--one-shot` and `--local`, uses a private temporary profile, and removes it on return. The selected provider still receives the prompt and context. Temporary profiles do not isolate the project filesystem or prevent network access.

This example assumes an OpenAI-compatible model named `demo` is already serving on loopback.

```sh
printf '%s\n' 'Summarize README.md' | ./werk \
  --ephemeral --policy read-only --review-profile \
  --model custom/demo --base-url http://127.0.0.1:8000/v1 \
  --max-steps 4 --output stream-json \
  --usage-file calls.jsonl --export-session run.loopthread
```

- Explicit `--data-dir` wins, followed by `BLOODYWERK_HOME`, `WERK_DATA_DIR`, `LOOP_DATA_DIR` and `~/.bloodywerk`. New profile directories use mode 0700 on POSIX. There is no automatic migration of earlier CLI data.
- `--model` overrides `WERK_MODEL` and its legacy alias `LOOP_MODEL`. With no override the host can use the selected model. A custom `--base-url` requires a qualified `provider/model` name.
- Relative CLI paths resolve from the invoking directory. `--cwd` selects the project and leaves the destinations of `--usage-file` and `--export-session` unchanged.
- `--review-profile` requires `--ephemeral --policy read-only`. Run-scoped `--skills-dir`, `--skills`, `--mcp-config` and repeated `--enable-model` require an ephemeral run. Use trusted configuration outside untrusted projects. For staged skills, omitted or blank selection means all and `[]` means none. An example selection is `'[{"name":"review","required":true}]'`.
- `--output text` prints assistant text to stdout and errors to stderr. `json` emits one v1 result containing the transcript in `events`. `stream-json` emits one JSON object per event followed by a v1 `cli.result` line without the repeated transcript. Use `status`, `error` and `artifacts` from the result to detect export failures after `turn.finished`.
- Exit codes for turns are 0 for completion, 1 for failure, 2 for invalid setup, 3 for a step or context limit and 130 for cancellation. SIGINT and SIGTERM during a running turn request cancellation. The host attempts both exports independently on graceful completion or cancellation. A hard kill can leave temporary state and incomplete files.
- Stdout, event data, profile contents and transcripts can contain private material. Inspect exported bundles before sharing them.

## Local desktop transport

`werk rpc NAME` accepts a JSON argument array via stdin or as a single additional argument. Omit an empty array at a terminal. Object keys must be distinct. A normal response is a single line of the form `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}`. RPC exits are 0 for a successful envelope, 1 for a host error and 2 for invalid CLI input. This interface grants the same local access as the user running the program. Pass only trusted requests.

```sh
./werk rpc getWorkspace '[]'
printf '%s\n' '[]' | ./werk rpc getSettings
printf '%s\n' '[{"prompt":"Summarize this project","policy":"read-only","interactive":true}]' \
  | ./werk rpc streamTurn
```

`streamTurn` is a CLI transport operation. It accepts the host's single-element `runTurn` array. Each new `CoreEvent` appears on a line as it arrives. The final line is the complete RPC envelope, including the result's `events` array. Look for `type` on an event before inspecting `ok` because tool results also carry `ok`. Check the returned `value.status` separately from the RPC exit code. For `awaiting-approval`, supply the same `threadId` and an `approval` object containing the pending `requestId` and the user's `decision` on the next call. Previously delivered events can appear in the final transcript. Use the pair of `sessionId` and `seq` to deduplicate them.

## Regression tests

```sh
blood test werkcli --timeout 60
blood build werkcli.main --release -o ./werk
BLOOD_NO_VERDICT_CACHE=1 BLOODYWERK_TEST_BIN="$PWD/werk" \
  blood test werkcli -k 'CLI end to end' --timeout 45
```

The first command exercises the parser, in-memory command fixtures, renderer, approvals, output formatting, signal handling and linked host. The last command launches the specified executable in isolated temporary directories. The same suite can run against a packaged binary by changing `BLOODYWERK_TEST_BIN` to its absolute path. Tests use a loopback HTTP server and system curl. The server withholds its response until the CLI emits `turn.started`, then withholds the final text until the CLI emits the first assistant fragment. Other cases cover a real SIGINT to the packaged child, independent export failure, a project file read at the step limit, the desktop RPC transcript, and carrying an unanswered desktop question across EOF and two CLI invocations.

## Upstream correspondence

| Upstream under `apps/cli/src` | Blood implementation |
| --- | --- |
| `index.ts`, `main.ts`, `args.ts`, `first-run.ts` | `main.blood`, `args.blood`, `chat.blood` |
| `commands/chat.ts`, `host/cards.ts`, `host/notify.ts` | `chat.blood`, `cards.blood`, `line.blood`, `terminal.blood` and terminal notifications |
| `commands/info.ts`, `commands/login.ts`, `host/oauth.ts` | `info.blood`, `settings.blood`, `login.blood`, `mcp.blood` |
| `commands/print.ts`, `output.ts`, `render.ts`, `artifacts.ts` | `output.blood`, `progress.blood`, `render.blood`, `artifacts.blood` |
| `host/connect.ts`, `host/turn.ts`, `host/run-model.ts`, `run-artifacts.ts` | `rpc.blood` and the shared `host`, `models`, `bundles` and `ledger` packages |

BloodyWerk uses direct local host calls and profile-backed persistence. It does not attach to upstream's Electron host socket. The CLI uses the terminal bell for approvals and long turns. Native desktop notifications are outside this CLI implementation. The first-run notice describes BloodyWerk's local storage and provider access.

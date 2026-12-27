# Models

Blood implementations of provider routing, model turns, catalog lookup, live discovery and USD pricing. The only package dependency is `bw`. The runtime invokes `/usr/bin/curl` through the Blood process API. Tests use ephemeral loopback listeners and synthetic credentials.

## Calling a model

The host supplies the services. Blood 0.0.25 restricts `std.sys.Host` to the executable or a test. No public entry point has a `fails` clause.

```blood
pub fn complete(request: str) -> str
    needs { std.sys.Env, std.sys.Clock, std.sys.Process }

pub service Cancellation { fn cancelled() -> bool }
pub service Deltas { fn text(value: str) }

pub fn complete_cancellable(request: str) -> str
    needs { std.sys.Env, std.sys.Clock, std.sys.Process, Cancellation }

pub fn complete_streaming(request: str) -> str
    needs { std.sys.Env, std.sys.Clock, std.sys.Process, Cancellation, Deltas }
```

All three take one JSON object encoded as a string. A minimal turn with an optional function tool looks like this.

```json
{
  "model": "ollama/qwen3:8b",
  "messages": [{"role":"user","content":"What is the weather in Málaga?"}],
  "tools": [{
    "type": "function",
    "function": {
      "name": "weather",
      "parameters": {
        "type": "object",
        "properties": {"city":{"type":"string"}},
        "required": ["city"]
      }
    }
  }],
  "maxTokens": 2048,
  "stream": true
}
```

- `model` is `provider/model`. Only the first slash is the provider separator. For example, `openrouter/anthropic/claude-sonnet-4-6` sends `anthropic/claude-sonnet-4-6` to OpenRouter.
- Optional connection fields are `baseUrl` (alias `baseURL`), `apiKey`, `adapter` and `keyless`. The caller resolves the stored credential and any model-specific override. Keep these objects in trusted host code.
- `messages` uses OpenAI chat roles `system`, `developer`, `user`, `assistant` and `tool`. Content can be text or an array of text and user `image_url` parts. Inline JPEG, PNG, GIF and WebP data URLs are supported. Gemini and native Ollama require inline image bytes. Other adapters also accept HTTPS image URLs.
- Send previous calls as assistant `tool_calls` with `id`, `type:"function"` and `function:{name,arguments}`. Arguments are a string encoding a JSON object. Follow with one `tool` message per call using `tool_call_id`. Preserve a returned Gemini `thoughtSignature` on the corresponding assistant tool call.
- Optional `effort` accepts `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`, `off` and `on`. A resolved model can supply its catalog `reasoning` control with `via`, `levels` and optional `budgets`. With that control the adapter selects a supported default if the requested effort is unavailable and translates budgets or toggles to native fields. `maxTokens` is an integer from 1 through 1,048,576. Anthropic defaults to 4,096. Chat accepts `responseFormat` or `response_format`, including the JSON object dialect.
- `fast:true` explicitly selects a supported priority tier from the bundled catalog. The adapter can send OpenAI `service_tier: "priority"` or Anthropic `speed: "fast"` with a fixed beta header when required. Arbitrary request headers and downloaded mode bodies never enter the HTTP request.

A successful result has this shape. The values illustrate a tool request.

```json
{
  "ok": true,
  "value": {
    "text": "",
    "toolCalls": [{"id":"call_0","name":"weather","arguments":"{\"city\":\"Málaga\"}"}],
    "usage": {"input":24,"output":10,"cacheRead":0,"cacheWrite":0,"reasoning":0},
    "finishReason": "tool_calls",
    "model": "ollama/qwen3:8b"
  }
}
```

`input` includes reads and writes. `output` includes reasoning. Anthropic may also report `cacheWrite1h`. Missing counts default to zero. Finish reasons are `stop`, `tool_calls`, `length` or `other`. The caller owns tool authorization, execution and schema checks. Duplicate argument keys, a malformed or interrupted call, refusal, transport error or missing completion return `{"ok":false,"error":"..."}`.

With `stream:true`, `complete_streaming` emits only visible answer text through `Deltas.text` as complete SSE or native Ollama NDJSON events arrive. A provider that answers with one ordinary JSON document produces one text callback after validation. Callbacks are synchronous. The final result includes the assembled text, complete tool arguments and usage. A failure after earlier deltas still returns an error. Treat deltas as provisional and avoid replaying the same text from the final result.

The cancellable entry points poll during pipe writes, reads, event processing and retry waits. Cancellation aborts and reaps curl and returns `bw.err("Cancelled")`. `complete` supplies a never-cancelled implementation. The two entry points without a callback still accept streamed responses.

## Provider connections

| Provider ID | Default protocol and endpoint | Key environment variables | Endpoint environment variable |
| --- | --- | --- | --- |
| `openai`, `openai-responses` | Responses at `https://api.openai.com/v1` | `OPENAI_API_KEY` | `OPENAI_BASE_URL` |
| `openai-chat` | Chat Completions at the same OpenAI base | `OPENAI_API_KEY` | `OPENAI_BASE_URL` |
| `openai-compatible` | Chat Completions at a configured base | `OPENAI_COMPATIBLE_API_KEY` | `OPENAI_COMPATIBLE_BASE_URL` |
| `custom` | Chat Completions at a supplied base | Explicit key or keyless | Supply `baseUrl` |
| `openrouter` | Chat at `https://openrouter.ai/api/v1` | `OPENROUTER_API_KEY` | `OPENROUTER_BASE_URL` |
| `deepseek` | Chat at `https://api.deepseek.com/v1` | `DEEPSEEK_API_KEY` | `DEEPSEEK_BASE_URL` |
| `anthropic` | Messages at `https://api.anthropic.com/v1` | `ANTHROPIC_API_KEY` | `ANTHROPIC_BASE_URL` |
| `google`, `gemini` | Gemini at `https://generativelanguage.googleapis.com/v1beta` | `GOOGLE_API_KEY`, `GOOGLE_GENERATIVE_AI_API_KEY`, `GEMINI_API_KEY` | `GOOGLE_GENERATIVE_AI_BASE_URL` |
| `google-vertex` | Gemini API key at `https://aiplatform.googleapis.com/v1/publishers/google` or Vertex ADC | `GOOGLE_VERTEX_API_KEY` | `GOOGLE_VERTEX_BASE_URL` |
| `bifrost` | Gateway root, adapter selected by model prefix | `BIFROST_API_KEY`, `BIFROST_VIRTUAL_KEY` | `BIFROST_BASE_URL` |
| `ollama`, `ollama-native` | Chat at `http://localhost:11434/v1` or native `/api/chat` | Optional `OLLAMA_API_KEY` | `OLLAMA_HOST` as a full URL |
| `lmstudio` | Chat at `http://localhost:1234/v1` | Optional `LMSTUDIO_API_KEY`, `LM_STUDIO_API_KEY` | `LMSTUDIO_BASE_URL` |
| `xai` | Chat at `https://api.x.ai/v1` | `XAI_API_KEY` | `XAI_BASE_URL` |
| `opencode-go` | Chat at `https://opencode.ai/zen/go/v1` | `OPENCODE_API_KEY` | Supply `baseUrl` to override |

Supply an API base including any required path prefix. The adapter appends the operation. For example, `custom` with `http://127.0.0.1:8000/v1` posts to `/v1/chat/completions`. Other compatible provider IDs require an explicit endpoint. Use `adapter:"openai-compatible"` for chat gateways, `adapter:"openai"` for Responses and `adapter:"ollama"` for native Ollama. A base ending in `/api` also selects native Ollama for the `ollama` provider.

Bifrost normalizes pasted gateway suffixes. Model prefixes select `/anthropic/v1`, `/genai/v1beta` or `/openai/v1` and preserve nested model names. The virtual key is carried in `x-bf-vk` and the selected provider's auth header. Gemini uses `x-goog-api-key`, Anthropic uses `x-api-key`, and other adapters use Bearer auth.

An explicit key has precedence. Environment keys are read from fixed provider-specific names only at the trusted default or the provider's configured environment base. A caller-supplied endpoint override needs a deliberately paired key or a keyless connection. `keyless:true` suppresses implicit credentials. Catalog metadata cannot select arbitrary process variables.

Vertex also accepts Google Application Default Credentials (ADC) with `project` and `location`, or the environment pair `GOOGLE_VERTEX_PROJECT` and `GOOGLE_VERTEX_LOCATION`. The Google Cloud CLI must already be configured. The adapter runs the installed `gcloud auth application-default print-access-token --quiet` helper with a 15-second limit. ADC requires a bare Gemini model ID and a standard Google endpoint. It uses a Bearer token on the project-specific regional or global endpoint. A supplied key selects Express Mode. Setting `keyless:true` alongside both project fields selects ADC without looking up an environment API key.

## RPC and ledger integration

```blood
pub fn methods() -> Vec<str>
pub fn call(name: str, args: str, root: str, cwd: str) -> str
    needs { std.sys.Fs, std.sys.Env, std.sys.Clock, std.sys.Process }
pub fn catalog(root: str) -> str needs { std.sys.Fs }
pub fn rates(root: str, model: str) -> str needs { std.sys.Fs }
```

`call` accepts a JSON argument array and returns a `bw.ok` or `bw.err` envelope. The dispatcher resolves stored IDs to the private objects below. `root` is the application state directory. `cwd` is unused.

| Method | Arguments | Value |
| --- | --- | --- |
| `getCatalog` | `[]` | Filtered provider array from a valid cache or the bundled offline snapshot |
| `refreshCatalog` | `[]` | New provider array after an explicit fetch of `https://models.dev/api.json` and atomic save |
| `getProviders` | `[]` | Provider definitions including adapters, counts, base URLs and public environment variable names |
| `detectLocalProviders` | `[]` | Keyless probes of the default Ollama and LM Studio addresses with `running`, `modelCount` and `models` |
| `discoverCredentialModels` | `[credential]` | Summaries for a resolved `{providerId,adapter?,baseUrl?,apiKey?,keyless?}` |
| `testModelKey` | `[modelObject,candidateKey]` | `true` after a validated, tool-free, 32-token probe using the candidate key alone |
| `priceUsage` | `[model,usage]` | USD components `input`, `cacheRead`, `cacheWrite`, `output`, `total`, `estimated`, or `null` for unknown prices or absent usage |

`modelObject` uses the credential fields plus `modelId`, or a full `model` or `id` string. The replacement probe has a 30-second budget and no general retries. Only settings and the dispatcher can save a candidate key.

`catalog(root)` reads the cache without fetching or writing. It returns a raw provider array or JSON `null` if there is no usable cache. Each provider has `id`, `name`, `adapter` and `models`. Each model has `id`, `name`, `contextWindow`, `maxOutput`, `reasoning` and `releaseDate`. Known metadata adds `lab`, `capabilities`, matching `cost` and `price` objects, `supportsFast` and `fastPrice`. Failed refreshes keep the previous cache at `root/models/catalog.json`. The cache has no automatic expiry. `getCatalog` has a bundled fallback covering 395 tool-capable text models across five providers.

`rates(root, "provider/model")` returns raw `ModelPrice` JSON or `null`, with no RPC envelope. It also accepts a serialized model object with `providerId` and `modelId`, a full `model` or `id`, or custom `price` or `cost`. Include `fast:true` on a model object for the fast rate. Rates are USD per million tokens. The highest context tier strictly below the input count overrides the corresponding base fields. Missing cache prices use the ordinary input price, and one-hour writes use the listed write price. Either makes the estimate flag true. `priceUsage` accepts the completion usage fields or the corresponding `inputTokens`, `outputTokens`, `cacheReadTokens`, `cacheWriteTokens` and `reasoningTokens` names.

## Operating limits

- The HTTP child receives a fixed argument vector and a minimal environment. Its URL, auth headers and JSON body travel down stdin as quoted curl configuration. Redirects, curl configuration files and proxy inheritance are disabled. System TLS verifies HTTPS. Plain HTTP is restricted to recognized local names and private or loopback IP ranges. Use HTTPS for sensitive traffic even on a local network.
- Generation has a 120-second budget and up to two retries for transient failures. Retry delays honor short integer `Retry-After` values. A compatible Chat endpoint explicitly requesting `max_completion_tokens` on HTTP 400 gets one request with the field renamed. Invalid, interrupted or timed-out responses are never replayed.
- Limits include a 64 MiB request, 32 MiB response, 128 KiB headers, 8,192 messages or parts per list, 256 tools or calls, 4 MiB per argument object, and 500,000 stream lines. The response is retained in memory within that bound while live text is delivered.
- Discovery handles native Gemini and Anthropic pagination within 16 pages, 8,192 entries and the request budget. Compatible endpoints can add LiteLLM metadata from `/model/info`. Ollama uses `/api/tags`, `/api/ps` and up to 64 time-bounded `/api/show` requests. LM Studio uses `/api/v0/models`. Older local servers can fall back to `/v1/models`. When a known remote provider denies or lacks listing with HTTP 403, 404, 405 or 501, catalog models can be offered. This is separate from testing a key. Bifrost and local discovery require a server response.
- API-key, Vertex ADC and local connections are covered. Subscription transports, provider-specific hosted tools, token-by-token tool dispatch and arbitrary media files are outside this package. The application owns credential storage, model settings, tool execution, event persistence, and the usage ledger.

## Upstream mapping and verification

The reference is Werk's `packages/core/src/intelligence/models`. Its `adapters`, `resolve-model.ts`, `bifrost.ts`, `headers.ts` and `test-connection.ts` map to provider resolution, request serialization, transport, reply parsing and the probe. `local-providers.ts` and `openai-compatible-discovery.ts` map to local and remote discovery. `catalog.ts`, `catalog-snapshot.json` and `usage/price.ts` supply catalog and pricing behavior. The bundled snapshot preserves the pinned upstream JSON with one model per line. When updating it, compare the inventories and representative prices in the catalog tests.

Run the isolated package checks from the repository root with Blood 0.0.25.

```sh
.local/verify models test
.local/verify models test --engine native --release --guard
.local/verify models check
.local/verify models lint
```

The tests exercise the system curl process against disposable loopback HTTP fixtures. Vertex credential handling is tested with an isolated environment, disabled native spawns for the Cloud SDK, and a local pipe containing synthetic data. The streaming fixtures withhold later chunks until the first callback is observed, and the cancellation fixture checks that curl closes an in-flight connection. No external provider credentials, live model endpoints or live catalog refreshes are required.

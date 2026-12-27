# Settings

Blood implementation of the Werk settings store, request validation, model selection, credential checks and subscription sign-in. The package depends on `bw`, `workspace` and `models`. All application code and tests use Blood. Host operations use the standard library and structured process arguments.

## RPC boundary

`settings.methods()` advertises the 17 methods below. `settings.call(name, args, root, cwd)` needs `std.sys.Fs`, `Env`, `Clock`, `Random`, `Process` and `Net`. Pass an absolute private state directory as `root`, an absolute working directory as `cwd`, and a JSON array string as `args`. It returns `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}`. Method names are case sensitive. Malformed tuples, duplicate keys, unknown fields and out-of-range values are rejected.

| Method | Positional arguments | Success value |
| --- | --- | --- |
| `getSettings` | `[]` | AppSettings |
| `updateSettings` | `[patch]` | AppSettings |
| `settings` | `[request]` | AppSettings |
| `addCredential` | `[credential]` | AppSettings |
| `updateCredential` | `[credentialId, update]` | AppSettings |
| `removeCredential` | `[credentialId]` | AppSettings |
| `testCredential` | `[credentialId]` | AppSettings with the completed check |
| `addModels` | `[models]` | AppSettings |
| `updateModel` | `[modelId, update]` | AppSettings |
| `removeModel` | `[modelId]` | AppSettings |
| `selectModel` | `[modelId]` | AppSettings, with the active thread updated if present |
| `subscriptionCliStatus` | `[provider]` | `{email?,plan?}` for an existing Claude CLI login, otherwise `null` |
| `signInSubscription` | `[provider, credentialId?]` | AppSettings after sign-in or reconnection |
| `cancelSubscriptionSignIn` | `[provider]` | `null` |
| `startChatGptSignIn` | `[credentialId?]` | `{sessionId,authorizeUrl}` |
| `completeChatGptSignIn` | `[sessionId, callbackUrl]` | `{status:"connected",settings}` or `{status:"retry",sessionId,authorizeUrl}` |
| `cancelChatGptSignIn` | `[sessionId]` | `null` |

The `models` package handles provider lists, catalog refresh, local detection, model discovery and replacement-key probes. It supplies cached model metadata through `models.catalog(root)`. With no usable refresh cache the pinned snapshot supplies 395 models across Anthropic, OpenAI, Google, Vertex and OpenRouter. A downloaded catalog cannot select environment variables or send existing keys to a different endpoint. A newly listed provider requires the user to supply its URL explicitly.

## Fields

`preferences.blood` defines the effective defaults and all patch ranges. AppSettings includes these fields.

- `policy`, `sandbox`, `network`, `rules`, `theme`, `iconTheme`, `hostId`, `featureFlags`, `telemetryEnabled`
- `credentials`, `models`, `defaultModelId`, `favoriteModels`, `smallModelId`, `subagentModelId`, `observerModelId`, `decisionModelId`
- `subagentAccess`, `subagentMaxSteps`, `subagentTimeoutMinutes`, `subagentMaxConcurrent`, `botTeamMaxDepth`, `maxSteps`, `maxImages`
- `voiceModelId`, `voiceName`, `voiceSpokenReplies`, `voiceInputMode`, `voiceAvailableProviders`
- `pushSnapshots`, `messageWhileRunning`, `memoryAskFirst`, `autoWorktrees`, `autoThreads`, `startThreadsIn`, `autoPullDefaultBranch`, `promptSuggestions`, `commitAttribution`, `worktreeCopy`, `archiveRetentionDays`, `turnHistoryMB`
- `daytona` with `apiUrl`, `managed`, `hasApiKey`, `hasGitToken`, `defaultPlacement` and `machineSize`

`updateSettings` takes a partial preferences object. Omitted values survive, and named feature flags merge. Use the top-level patch fields `daytonaApiUrl`, `daytonaApiKey`, `gitToken`, `defaultPlacement` and `machineSize` for cloud preferences. An empty or null cloud secret clears it. Use dedicated methods for credentials, models, rules and themes. Favorites use `{modelId, effort?, contextLimit?, fast?}`. Unknown favorites are dropped and IDs are deduplicated.

A credential input uses `{name, providerId, adapter?, baseURL?, apiKey?, project?, location?}`. Only custom credentials select the adapter. Supported adapters are `anthropic`, `openai`, `google`, `google-vertex` and `openai-compatible`. Keyless custom OpenAI-compatible, Ollama and LM Studio endpoints are supported. Vertex can instead use a project and location for ADC. Updates may edit the name, endpoint, key, project and location. Changing a keyed endpoint requires re-entering the key. The public summary includes `id`, `providerName`, `hasKey`, `status`, `statusMessage?`, `modelCount`, `isLocal?` and applicable account fields `authKind`, `accountEmail`, `accountPlan`.

A catalog input uses `{kind:"catalog",providerId,modelId,credentialId?}`. Custom models require `{kind:"custom",name,modelId,credentialId,contextWindow,reasoning}` and may supply `price` and `capabilities`. Reasoning takes an ordered string array, an empty array or `"toggle"`. Custom prices have `input` and `output` with optional `cacheRead` and `cacheWrite`, all USD per million tokens. Capabilities are boolean overrides for `tools`, `vision`, `pdf`, `reasoning`, `structuredOutput` and `streaming`. Updates also accept `effort`, `fast`, `contextLimit` and `credentialId`. Public summaries distinguish `source`, `keySource`, the configured cap, supported effort levels, optional fast mode, custom price and whether the model is removable.

The `settings` method takes a tagged object with `type` equal to `settings.` plus one of these operations.

| Operation | Other fields |
| --- | --- |
| `setPolicy`, `setTheme`, `setIconTheme` | `policy`, `theme` or `iconTheme` respectively |
| `addRule`, `removeRule` | `rule` with `decision` and an exec, write, MCP, external directory or app match |
| `addCredential`, `updateCredential`, `removeCredential` | `credential`, or `credentialId` with `update` for changes and optional `keepModels` on removal |
| `addModels`, `updateModel`, `removeModel` | `models`, or `modelId` with `update` for changes |
| `selectModel` | `modelId`, optional `threadId`, `effort`, `fast` |
| `setThreadAccess` | `threadId` plus optional `policy`, `network`, `effort`, `fast` |
| `setThreadContext`, `setThreadSubagentModel`, `setThreadSubagentEffort` | `threadId` plus `contextLimit`, `modelId` or `effort` respectively. Null resets an override |

Thread state goes through `workspace.change_settings`. The direct `selectModel` method finds the active thread with `workspace.call("getSession", ...)`. The host remains responsible for UI events and applying changes to live turns.

## Trusted host calls

These functions are outside the RPC dispatch table. Keep their inputs and private JSON out of logs, client messages and crash reports.

- `settings.resolve(root, model)` resolves a saved ID, unambiguous case-insensitive display name or model ID, a provider spec such as `openai/gpt-5.5` or `openai:gpt-5.5`, or the default for an empty string or `default`. The result is raw JSON or `null`. It includes `model` as `provider/id`, `modelId`, `providerId`, `adapter`, inference limits, effort and optional `credentialId`, `apiKey`, `baseUrl`, `baseURL`, `project`, `location`, `keyless`, `authKind` and `subscription`. Only enabled models get an `id` eligible for replacement-key testing. The endpoint and authentication come from the same binding. A locked saved key never falls through to an environment key.
- `settings.credential(root, id)` returns a private connection with `usable` and compatible endpoint and auth fields, or raw `null` for a missing or unavailable connection. Subscription data stays distinct from ordinary API keys. Refresh and identity tokens are never returned.
- `settings.save_tested_key(root, id, original, key)` takes the raw model ID and exact private string returned by `resolve(root,id)` before the host successfully probed the candidate with `models.call("testModelKey", ...)`. It compares under lock and returns an AppSettings RPC envelope. Unknown, changed and subscription connections are rejected. A saved model with no credential gets one only on successful publication.

All three need `Fs`, `Process` and `Random`. Resolution and compare-and-save also need `Env`. They do not declare `fails`.

## Storage, checks and sign-in

The private `<root>/settings` directory must have mode 0700. New metadata files are set to 0600 and flushed before publication. A file lock serializes mutations. `settings.json` contains versioned metadata and opaque secret references. Each replacement gets a new OS vault slot, bound to the root, credential and endpoint. Secrets are written and read back before the atomic `bw.save`. A failed write retires the staged slots. Old slots are removed after publication, with unsuccessful retirements retained for retry. Corrupt or incompatible documents are refused. There is no plaintext fallback and no migration of old Werk settings or auth files.

The vault uses macOS Keychain through `/usr/bin/security` or Linux Secret Service through `/usr/bin/secret-tool`. Unlock the service and install its command-line client where needed. Secret values enter via stdin. Static provider definitions select environment keys, including `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GOOGLE_API_KEY`, `GOOGLE_GENERATIVE_AI_API_KEY`, `GEMINI_API_KEY`, `GOOGLE_VERTEX_API_KEY`, `OPENROUTER_API_KEY`, `BIFROST_API_KEY`, `BIFROST_VIRTUAL_KEY`, `DEEPSEEK_API_KEY`, `OPENCODE_API_KEY` and `XAI_API_KEY`. Vertex supports the `GOOGLE_VERTEX_PROJECT` and `GOOGLE_VERTEX_LOCATION` pair. Detached models honor the same allowlisted base URL overrides as the adapter, including `OPENAI_BASE_URL`, `ANTHROPIC_BASE_URL` and `OLLAMA_HOST`. A saved credential takes precedence over environment settings.

`testCredential` runs synchronously on request. Adding or editing an API credential does not start a background inference call. The result is `connected`, `untested` or `error` with a sanitized message. A saved model or native default gets a small live probe. An unselected compatible endpoint or gateway must return a live model list. A catalog fallback cannot validate access. Vertex ADC checks use the Google Cloud CLI and Google's own endpoint. Checks run outside the settings lock and stale results cannot overwrite an edited connection.

Subscription provider IDs are `anthropic` and `openai`. Claude requires Claude Code 2.1.280 or later and a successful tool-free probe. A headless host can reuse a verified local session. Set `BLOODYWERK_DESKTOP=1` only on desktop hosts to permit CLI login and the local browser opener. `BLOODYWERK_CLOUD_ONLY=1` or `BLOODYWERK_OWN_MACHINE=0` blocks local subscription sign-in and CLI inspection. The two-step ChatGPT flow also works on a remote host.

ChatGPT sign-in uses OpenAI's dynamic OAuth client, PKCE, nonce, state, an exact redirect, HTTPS via system curl and RS256 verification via system OpenSSL. Manual sign-in expects the complete URL beginning with `http://127.0.0.1:1455/auth/callback?`. Desktop sign-in binds an ephemeral loopback port. Proofs expire after ten minutes. A rejected first grant can trigger one retry with fresh proof material. Cancellation invalidates the saved session and prevents late publication. An already executing CLI or HTTP subprocess can still run until it returns or times out. The credential check refreshes expiring ChatGPT access tokens. Subscription and ADC inference support beyond checks depends on the consuming model transport.

## Source mapping and verification

The port follows Werk's `packages/protocol/src/settings.ts`, `host-api/inputs.ts`, `host-api/ipc.ts`, `packages/host/src/stores/settings-store.ts`, `settings-apply.ts`, `handlers/settings-handlers.ts` and the core subscription implementations. The compact offline rows derive from the pinned core `catalog-snapshot.json`.

From the repository root run the isolated package suite and finish gates.

```sh
.local/verify settings test packages/settings --engine native
.local/verify settings check
.local/verify settings lint packages/settings
```

Tests use temporary directories, fake environment variables, fake vault/CLI/issuer responses, a synthetic signed OIDC fixture, actual OpenSSL verification and real loopback HTTP probes. They do not open a browser, call an external service, use a personal account or access the user's OS keychain. Real provider sign-ins and live OS vault interoperability remain unverified.

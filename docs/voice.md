# Voice input on macOS

Enable **Voice input** in Settings, then choose **On this Mac** or a configured voice provider. Review who receives the audio and choose **Allow**. BloodyWerk asks once for each provider and address, and asks again before it uses another one. Then open the microphone in chat. Wait for **Listening** before speaking.

Choose **Manually** to end the recording with **Finish**. **After a pause** ends it after about one second of silence following speech. **Cancel** discards the pending draft. If you chose a cloud provider, audio already sent to it cannot be recalled.

The transcript goes into the editor for review. Short commands such as “Send it”, “Cancel”, “New thread” or “Stop generating” can offer a button. Choose the button to confirm or **Use as text** to keep the words. The helper cannot run commands, send messages, change threads or call tools. It accepts one utterance per launch. There is no background listener or global microphone shortcut.

In the foreground chat window, **Command+Shift+Space** starts or finishes a recording. The corresponding control binding is **Control+Shift+Space** on other platforms. Microphone capture currently requires macOS. In manual mode, Space is also available when the page has focus. Text fields, buttons, modal dialogs, menus and shortcut capture keep their normal keys.

## Review local actions

Choose the waveform button in the toolbar to type a request. During a recording you can also say “Werk, open waiting thread” or “BloodyWerk, toggle sidebar”. The prefix opens the same review panel with the transcript ready to edit. Ordinary speech stays in the draft. Choose **Review** to inspect the next operation. Check the destination, the text and any listed files, then use the labeled action button to confirm it. **Cancel** discards the pending step. It cannot undo an operation already sent to the host.

Requests include “open settings voice”, “read this tab”, “send message Check the release notes” and “type in terminal git status”. Typing in a terminal leaves Return to you. “Run in terminal” explicitly submits a single line. Terminal actions require a local checkout. Use **Guide** to see the current workspace, available views and local command API. The last six requests and outcomes are kept in memory. “End voice session” clears them after review.

The keyboard input also accepts a structured request or a short app script. Spoken transcripts cannot select these grammars. For example, the following script asks you to confirm the matching thread, waits for it to open and then asks to read that view.

```text
await app.threads.switch('Fix auth')
return await app.view.read()
```

```json
{"tool":"send_message","args":{"text":"Please check the release notes","include_draft":true}}
```

A Blood interpreter parses the script locally. It supports simple values, objects, arrays, conditionals, selected array callbacks and explicitly named app methods. It rejects ambient globals, dynamic calls, loops and arbitrary file or process access. A request can contain at most 12,288 UTF-8 bytes, 1,024 syntax nodes and 20 desktop operations. A script can update a draft, navigate, read context or propose work through the same desktop actions as the panel. Each host operation needs review, including reads. Git staging adds a review of the discovered paths. Review comments appear in the final message before you confirm it. Thread history retains its own confirmation for renames, archives, deletion and forks. Attachments and persistent permission rules require their usual desktop controls. Changes to the active workspace, draft, selection or approval can invalidate a review. A later failure leaves earlier confirmed operations in effect.

## Privacy and provider choice

**On this Mac** uses Apple Speech with on-device recognition required. It asks macOS for Microphone and Speech Recognition permissions. If the locale, system language data or recognizer does not support on-device transcription, the request stops. There is no cloud fallback. Check **System Settings → Privacy & Security** for permissions and **Keyboard → Dictation** for language support.

**Cloud models** use the selected provider’s realtime WebSocket service with system TLS. Sharing audio requires consent, once for each provider and address. Switching voice input off forgets it. The helper sends microphone audio, the selected model and voice configuration, and a short dictation instruction. It sends no project files, chat history, app snapshot or tool definitions. The selected provider’s retention terms and usage charges apply. Spoken replies are optional. Playback uses the received mono 24 kHz audio after capture stops. Only input transcription events can populate the editor.

For **xAI** only, the microphone review appears before each recording in a titled thread and can also show **Share thread title with xAI for this recording**. The option starts off for every recording. Select it only if you want the displayed title to help transcription. A changed title requires another review. During a recording that began with title sharing enabled, **Share this new title with xAI** sends the newly displayed value. No title follows navigation or edits automatically. Only the exact confirmed title is eligible. The local command panel’s context, editor selection, recent requests and draft stay out of the provider session.

| Destination | Models in Settings | Audio input | Authentication |
| --- | --- | --- | --- |
| Apple | On this Mac | Native device format | macOS permissions |
| OpenAI | GPT Realtime 2.1, GPT Realtime 2.1 Mini | 24 kHz PCM16 | Bearer header to `api.openai.com` or the saved base URL |
| Google | Gemini Live 1, Gemini 4 Live | 16 kHz PCM16 | Single-use Gemini Live token for `generativelanguage.googleapis.com` or the saved base URL |
| xAI | Grok Voice 2.0 | 24 kHz PCM16 | Ephemeral client secret subprotocol for `api.x.ai` or the saved base URL |

Availability depends on account, model and region. Add a key in Settings. As in Werk, voice uses the first saved key of the provider together with the base URL of that connection, and a custom connection that uses the OpenAI or Google protocol also counts. The key, the short-lived session and the audio go only to that address, so a proxy or a gateway receives them. The consent names the address, with the port if it is not the default one, when it is not exactly the provider’s. The desktop sends the reviewed scheme, host and port to the helper. If the helper would connect to another address, it stops before any request and before the microphone opens. Settings accepts plain `http://` only for this computer and the local network, and then the WebSocket is not encrypted either. Subscriptions are ineligible. If a saved key is missing from `settings/auth.json` or cannot be read there, voice uses the next saved key of the provider, and after the last one the environment key, as in Werk. The consent then names the address of that key. An environment key goes only to the provider. As in Werk, voice does not read `OPENAI_BASE_URL`, `GOOGLE_GENERATIVE_AI_BASE_URL` or `XAI_BASE_URL`. Save a connection with a base URL to use another endpoint. With `BLOODYWERK_VOICE=1`, voice uses only `OPENAI_API_KEY`, `GEMINI_API_KEY` or `XAI_API_KEY`, ignores saved connections and always connects to the provider. `BLOODYWERK_VOICE=0` blocks cloud signalling. The desktop still requires the voice preference and the consent.

The helper keeps audio in memory and writes no audio or transcript files. It sends status, level and transcript events over private process pipes. The editor and chat follow their ordinary draft and conversation persistence rules. Control messages never carry an API key or a session URL. The `origin` in the start message can only stop a recording. It never selects where the audio goes.

## Packaging

Build the app with the repository’s macOS packaging scripts. The Blood entry point `platform.microphone.main` builds `bloodywerk-mic`. Sign it alongside `werk` in `Contents/MacOS`. The bundle needs `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription`. A hardened or sandboxed build must have the audio-input entitlement where required. A helper launched outside an app with the necessary privacy descriptions refuses to request access.

The existing `--status` branch only reports AVFoundation authorization. The host’s `voiceRequestMicPermission` opens system settings. Neither starts recording. Only the desktop’s explicit `--listen` path can start the engine. The WebRTC offer exchange and short-lived token RPCs remain available to callers implementing their own media transport. The helper uses WebSockets for all three cloud providers.

## Desktop process protocol

Use a new helper for every utterance. After the user has agreed to the destination, write one UTF-8 JSON object followed by a newline to stdin. Keep the pipe open through finalization. These are representative messages for local input and for a user who explicitly selected Google.

```json
{"op":"start","provider":"apple","mode":"ptt","consent":true}
```

```json
{"op":"start","provider":"google","model":"google/gemini-live-1","voice":"Puck","origin":"https://generativelanguage.googleapis.com","root":"/absolute/app/data","mode":"vad","consent":true,"networkConsent":true,"spokenReplies":false}
```

- `provider` defaults to `apple`. A cloud provider must be explicit and requires `networkConsent:true` and `origin`. `origin` is the address that the user reviewed, as a lowercase scheme and host with a port only if it is not the default one. `root` is the absolute application data directory for the saved settings resolver. Supply it for cloud input unless using the environment-only resolver.
- `mode` is `ptt` for manual finish or `vad` for local voice detection. `locale` is an optional Apple locale identifier. Cloud `model` accepts the configured ID with or without its provider prefix. `voice` selects a supported speaker for that provider. `spokenReplies` defaults to false. For Apple, an explicit helper request for spoken feedback plays a fixed local acknowledgement.
- For xAI, an approved title adds both `"titleConsent":true` and `"title":"Release notes"` to the start message. A separately reviewed replacement uses `{"op":"title","titleConsent":true,"title":"Updated release notes"}` on the same pipe. Titles must be nonempty, single-line text of at most 180 UTF-8 bytes. Replacements require initial title consent. While an xAI response is in progress, only the last approved replacement is retained. The helper waits for `response.done` before emitting the update and for `session.updated` before the next one. Cancellation clears queued titles.
- Write `{"op":"finish"}` followed by a newline to end capture. A finish before listening cancels startup. Write `{"op":"cancel"}` or close stdin to discard. Closing stdin after a finish also cancels. A second start is invalid.
- The helper emits newline-delimited JSON to stdout. Status values are `authorizing`, `connecting`, `listening`, `thinking` and `speaking`. Level values are numbers from 0 to 1. Partial transcripts replace the previous preview. Exactly one terminal event is expected while the output pipe remains open.

```jsonl
{"type":"status","status":"listening"}
{"type":"level","level":0.26}
{"type":"partial","text":"New"}
{"type":"status","status":"thinking"}
{"type":"final","text":"New thread.","action":"newThread"}
```

A final action is `send`, `cancel`, `newThread`, `stopTurn` or `none`. It is always a suggestion. Other terminal events are `{"type":"cancelled"}` and `{"type":"error","message":"…" }`. Read the final error even when the helper exits with status 1. Success and cancellation exit with status 0. Unknown arguments exit with status 64 on macOS.

Capture is bounded at 55 seconds. Automatic mode times out after ten seconds without sustained speech. Stalled microphone data, lost connections, oversized messages and finalization timeouts stop the session. Each control line is limited to 8 KiB and each transcript to 32 KiB. Spoken replies are limited to 20 seconds. The helper reports errors without echoing raw provider failures.

## Verification and upstream mapping

```sh
blood --frozen check apps/desktop
blood --frozen test apps/desktop -k 'Native voice'
blood --frozen check packages/platform
blood --frozen test packages/platform --engine native
blood --frozen build platform.microphone.main -o build/bin/bloodywerk-mic --release --opt z --lto full
```

The tests use injected permission states, synthetic samples, provider events and temporary data. macOS tests also construct in-memory `AVAudioPCMBuffer` objects and WebSocket metadata and exercise a callback on a worker thread. They never start the audio engine, request permissions, play sound or open a provider connection. Live recognition quality, device behavior and account-specific service availability need a separate user-initiated check on an authorized Mac.

The desktop tests exercise the native toolbar, review cards, editor selection, session changes and host request queue with synthetic replies. The [case register](../parity/pairs/voice.tsv) records the scope of corresponding upstream assertions. Provider tests use an in-memory transport for the official endpoints. Others use a connection with a loopback base URL, and check the real requests, the WebSocket address and the time limit there. They never contact an external account.

The source mapping follows Werk’s `features/voice/voice-models.ts`, `realtime-client.ts`, `ws-realtime-clients.ts`, `use-voice-control.ts`, `voice-actions.ts` and `voice-script-runner.ts`. See [the helper protocol](../packages/platform/voice_media.blood), [provider envelopes](../packages/platform/voice_media_wire.blood), [capture lifecycle](../packages/platform/voice_media_turn.blood) and [desktop integration](../apps/desktop/voice.blood). The [local Objective-C block support](../notices/objc/README.md) is adapted from the pinned Blood release.

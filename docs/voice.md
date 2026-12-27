# Voice input on macOS

Enable **Voice input** in Settings, then choose **On this Mac** or a configured voice provider. Open the microphone in chat and review the destination before starting each recording. Wait for **Listening** before speaking.

Choose **Manually** to end the recording with **Finish**. **After a pause** ends it after about one second of silence following speech. **Cancel** discards the pending draft. If you chose a cloud provider, audio already sent to it cannot be recalled.

The transcript goes into the editor for review. Short commands such as “Send it”, “Cancel”, “New thread” or “Stop generating” can offer a button. Choose the button to confirm or **Use as text** to keep the words. The helper cannot run commands, send messages, change threads or call tools. It accepts one utterance per launch. There is no background listener or global microphone shortcut.

## Privacy and provider choice

**On this Mac** uses Apple Speech with on-device recognition required. It asks macOS for Microphone and Speech Recognition permissions. If the locale, system language data or recognizer does not support on-device transcription, the request stops. There is no cloud fallback. Check **System Settings → Privacy & Security** for permissions and **Keyboard → Dictation** for language support.

**Cloud models** use the selected provider’s realtime WebSocket service with system TLS. Each launch requires separate consent to share audio. The helper sends microphone audio, the selected model and voice configuration, and a short dictation instruction. It sends no project files, chat history, app snapshot or tool definitions. The selected provider’s retention terms and usage charges apply. Spoken replies are optional. Playback uses the received mono 24 kHz audio after capture stops. Only input transcription events can populate the editor.

| Destination | Models in Settings | Audio input | Authentication |
| --- | --- | --- | --- |
| Apple | On this Mac | Native device format | macOS permissions |
| OpenAI | GPT Realtime 2.1, GPT Realtime 2.1 Mini | 24 kHz PCM16 | Bearer header to `api.openai.com` |
| Google | Gemini Live 1, Gemini 4 Live | 16 kHz PCM16 | Single-use Gemini Live token for `generativelanguage.googleapis.com` |
| xAI | Grok Voice 2.0 | 24 kHz PCM16 | Ephemeral client secret subprotocol for `api.x.ai` |

Availability depends on account, model and region. Add a key for the official API endpoint in Settings. Subscription and custom-endpoint credentials are ineligible. The existing environment-only provider resolver supports `BLOODYWERK_VOICE=1` with `OPENAI_API_KEY`, `GEMINI_API_KEY` or `XAI_API_KEY`. `BLOODYWERK_VOICE=0` blocks cloud signalling. The desktop still requires the voice preference and confirmation for each launch.

The helper keeps audio in memory and writes no audio or transcript files. It sends status, level and transcript events over private process pipes. The editor and chat follow their ordinary draft and conversation persistence rules. Control messages never carry an API key, session URL or alternate endpoint.

## Packaging

Build the app with the repository’s macOS packaging scripts. The Blood entry point `platform.microphone.main` builds `bloodywerk-mic`. Sign it alongside `werk` in `Contents/MacOS`. The bundle needs `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription`. A hardened or sandboxed build must have the audio-input entitlement where required. A helper launched outside an app with the necessary privacy descriptions refuses to request access.

The existing `--status` branch only reports AVFoundation authorization. The host’s `voiceRequestMicPermission` opens system settings. Neither starts recording. Only the desktop’s explicit `--listen` path can start the engine. The WebRTC offer exchange and short-lived token RPCs remain available to callers implementing their own media transport. The helper uses WebSockets for all three cloud providers.

## Desktop process protocol

Use a new helper for every utterance. After a user confirms, write one UTF-8 JSON object followed by a newline to stdin. Keep the pipe open through finalization. These are representative messages for local input and for a user who explicitly selected Google.

```json
{"op":"start","provider":"apple","mode":"ptt","consent":true}
```

```json
{"op":"start","provider":"google","model":"google/gemini-live-1","voice":"Puck","root":"/absolute/app/data","mode":"vad","consent":true,"networkConsent":true,"spokenReplies":false}
```

- `provider` defaults to `apple`. A cloud provider must be explicit and requires `networkConsent:true`. `root` is the absolute application data directory for the saved settings resolver. Supply it for cloud input unless using the environment-only resolver.
- `mode` is `ptt` for manual finish or `vad` for local voice detection. `locale` is an optional Apple locale identifier. Cloud `model` accepts the configured ID with or without its provider prefix. `voice` selects a supported speaker for that provider. `spokenReplies` defaults to false. For Apple, an explicit helper request for spoken feedback plays a fixed local acknowledgement.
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
blood --frozen check packages/platform
blood --frozen test packages/platform --engine native
blood --frozen build platform.microphone.main -o build/bin/bloodywerk-mic --release --opt z --lto full
```

The tests use injected permission states, synthetic samples, provider events and temporary data. macOS tests also construct in-memory `AVAudioPCMBuffer` objects and WebSocket metadata and exercise a callback on a worker thread. They never start the audio engine, request permissions, play sound or open a provider connection. Live recognition quality, device behavior and account-specific service availability need a separate user-initiated check on an authorized Mac.

The source mapping follows Werk’s `features/voice/voice-models.ts`, `realtime-client.ts`, `ws-realtime-clients.ts` and `use-voice-control.ts`. See [the helper protocol](../packages/platform/voice_media.blood), [provider envelopes](../packages/platform/voice_media_wire.blood), [capture lifecycle](../packages/platform/voice_media_turn.blood) and [desktop integration](../apps/desktop/voice.blood). The [local Objective-C block support](../notices/objc/README.md) is adapted from the pinned Blood release.

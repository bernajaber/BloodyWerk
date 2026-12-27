# macOS WebKit panel

BloodyWerk uses this optional Apple Silicon helper for thread-owned browser tabs, thumbnails and static project page previews. All source and tests are Blood. The helper uses the system Objective-C runtime, AppKit, Foundation and WebKit, plus the system curl executable for HTTP. Its only package dependencies are the workspace packages `bw` and `platform`.

## Build and test

From the repository root, build both executables into the same directory. Use a macOS login session with a window server. Package and sign the helper beside `werk` for distribution.

```sh
mkdir -p build/bin
blood --frozen build werkcli.main -o build/bin/werk
blood --frozen build webpanel.main -o build/bin/bloodywerk-webpanel
blood --frozen check packages/platform packages/webpanel
blood --frozen lint packages/platform packages/webpanel
BLOOD_NO_VERDICT_CACHE=1 BLOODYWERK_TEST_BIN="$PWD/build/bin/werk" \
    blood --frozen test packages/platform packages/webpanel --engine native --release --timeout 150
```

The end-to-end test accepts an absolute `BLOODYWERK_TEST_BIN` path, so it also runs against the installed pair. It skips without a CLI or outside macOS arm64. It uses a temporary home, an ephemeral loopback listener and hidden views. It compares actual JPEGs for inline and linked CSS and images, checks image dimensions, exercises tabs, redirects, history, cancellation and session restart, and verifies that static previews never contact the listener. Public host resolution tests use in-memory DNS fixtures. Tests do not open external sites, use personal profiles, or interact with a running browser.

## Desktop contract

Use the local RPCs in [platform](../platform/README.md#browser-and-link-cards). The UI chooses when to open, navigate, show or hide a tab. A navigation or history operation waits for its result. While it runs, another CLI request can list tabs, cancel with `browserGo`, or close the tab. A load failure preserves the last committed document and history. `loadFailed` and `redirected` are transient response flags. Re-read `browserTabs` for changes initiated by a link in a panel. There are no Electron push events.

Each loaded tab uses a real WKWebView. Positive bounds request a separate titled NSWindow in screen points, constrained to the visible screen. Null or empty bounds hide it. The desktop and helper are separate processes, so a panel is a companion window. Closing that window leaves the tab available. The desktop can show a hidden tab using its 640-pixel-wide JPEG. A blank, displayed, closed or uncapturable tab returns `null` for a thumbnail. Static HTML previews return a 1280 × 800 JPEG. Both use only WKWebView's own snapshot API with JPEG quality 0.75.

The service keeps at most 100 tabs, 100 history entries per tab, 16 MiB of page and address data, four hidden views, eight displayed placements and four concurrent loads. A discarded view can be rebuilt from its in-memory passive document without repeating a request. Closing the last tab or losing the original desktop or shell ends the session. No page or history file is written by the service. WebKit can store its fixed content filter in the helper's private home.

## Trust boundaries

- The host resolves only the adjacent `bloodywerk-webpanel` executable and rejects symlinks and group or world writable files. The helper runs with a minimal environment in a private directory under the app's platform data root. It exchanges bounded JSON on stdin and stdout. A private Unix socket carries tab RPCs with same-user peer checks, directory and socket permissions, deadlines and a single server lock. Each request is validated at both ends.
- Project preview accepts one inline HTML string, up to 1 MiB within the host's encoded RPC limit. It has no base URL or access to project files, links, network resource loading or the tab service. Its one-shot renderer creates a nonpersistent WebKit data store. There is no script bridge or evaluation interface.
- Web documents also render offline. The markup pass rebuilds an allowlist of passive HTML and SVG, preserves text, inline styling and inline raster images, and removes scripts, forms, frames, event handlers, file references and automatic navigation. WebKit enforces a restrictive content security policy, content blocker and navigation delegate. Media playback, AirPlay, JavaScript and automatic windows are disabled. The view receives an in-memory page with opaque link indices. A user link activation returns its index to the helper for a separate validated navigation.
- Only an explicit browser navigation, history action, reload or page link gesture can start network work. A supervised fetch process issues anonymous HTTP(S) GETs. Each hop validates its URL, resolves once and pins the numeric destination. Curl receives its URL via stdin, with config files, proxies, credentials and automatic redirects disabled. The helper verifies the connected peer, follows at most eight redirects and refuses HTTPS downgrades. Public requests require globally routable results and ports 80 or 443. Loopback is limited to `localhost`, `127.0.0.1` and `[::1]`. Requests and redirects cannot move between public and loopback destinations. Only an explicit new navigation can change that choice.
- Main responses are limited to 1 MiB. A page may include up to twelve same-origin stylesheets or raster images, pinned to the main response's address, each at most 512 KiB with 2 MiB of inserted markup. Assets do not follow redirects or load recursive imports. Cross-origin images, remote fonts, scripted applications, login sessions, downloads and media are unsupported. For a public page, `browserLaunch` supports an explicit handoff to the system browser. No browser profile or cookies are imported.
- Without the helper, the host retains the portable address-history and system-opener fallback. Loaded-page thumbnails and static previews report that the macOS helper is required.

The upstream references are Werk's `apps/desktop/src/main/browser.ts` and `packages/protocol/src/host-api/ipc.ts`. This implementation covers the user-facing browser methods and the local static project-preview extension. It intentionally exposes no agent page control, DOM access or desktop capture.

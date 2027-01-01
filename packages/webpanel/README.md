# macOS WebKit panel

BloodyWerk uses this optional Apple Silicon helper for thread-owned browser tabs, thumbnails, static project page previews and windows for interactive pages. All source and tests are Blood. The helper uses the system Objective-C runtime, AppKit, Foundation and WebKit, plus the system curl executable for HTTP. Its only package dependencies are the workspace packages `bw` and `platform`.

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

The end-to-end test accepts an absolute `BLOODYWERK_TEST_BIN` path, so it also runs against the installed pair. It skips without a CLI or outside macOS arm64. It uses a temporary home, an ephemeral loopback listener and hidden views. It compares actual JPEGs for inline and linked CSS and images, checks image dimensions, exercises tabs, redirects, history, cancellation and session restart, and verifies that static previews never contact the listener. The navigation tests use local socket pairs, an adjustable clock, simulated WebKit events and in-memory HTTP and DNS fixtures. They exercise the same redirect, cancellation, settlement and tab code as the helper. Tests do not open external sites, use personal profiles, or interact with a running browser.

## Desktop contract

Use the local RPCs in [platform](../platform/README.md#browser-and-link-cards). The UI chooses when to open, navigate, show or hide a tab. A navigation or history request waits up to 30 seconds for a result. If the page is still loading, it returns the last committed tab with `loading` set to `true`. The desktop checks `browserTabs` every 750 ms until loading ends. Other callers can read that list after a delayed result or a link click. There are no Electron push events.

A transfer has a separate 45-second limit. The helper checks the pending WebKit view for up to five seconds, then waits up to 200 ms for a late title. Stop and replacement navigation preserve the last committed document and release the old worker or pending view. Closing the tab returns `loadFailed` to a waiting caller and disposes the tab. A failed page also leaves the last committed document and history intact. `loadFailed` and `redirected` apply only to the original response.

Each loaded tab uses a real WKWebView. Positive bounds request a separate titled NSWindow in screen points, constrained to the visible screen. Null or empty bounds hide it. The desktop and helper are separate processes, so a panel is a companion window. Closing that window leaves the tab available. The desktop can show a hidden tab using its 640-pixel-wide JPEG. A blank, displayed, closed or uncapturable tab returns `null` for a thumbnail. Static HTML previews return a 1280 × 800 JPEG. Both JPEG paths use WKWebView's snapshot API at quality 0.75. Reviewed mod previews use the same offline renderer and return a PNG at the requested width of 420 or 1200 pixels. Other mod widths are refused before a view is created.

The service keeps at most 100 tabs, 100 history entries per tab, 16 MiB of page and address data, four hidden views, eight displayed placements and four concurrent loads. A discarded view can be rebuilt from its in-memory passive document without repeating a request. Closing the last tab or losing the original desktop or shell ends the session. No page or history file is written by the service. WebKit can store its fixed content filter in the helper's private home.

## Interactive pages

`--live` opens one saved page in its own titled window with its scripts running. `--inspect` draws the same page in a borderless window outside every screen, runs Werk's page check for at most fifteen seconds and returns the errors, problems, text and a picture up to 960 pixels wide. These modes share nothing with the static previews and browser tabs, whose JavaScript stays off.

- The host sends one record on standard input: the page's files as the preview service answered them, with their type and policy, and the kit files that are installed. The limits are 50 MiB and 5,000 files for the page and 16 MiB for the kit. The script that the service adds to each page has its own 16 MiB. A file the preview service refuses is absent and answers 404.
- A page is drawn at the address that Werk gives it. Only a page on the design kit gets the mode and the layout after `#`. The fifteen seconds include the picture. WebKit hides the message of an error in the page's own scripts. If a check finds such an error, it draws the page a second time, in the time that is left, only to read the messages.
- `live_rules.blood` holds every decision as a pure function, tested on all systems. `live_view.blood` only carries the answers to and from WebKit.
- Each window is a separate process. It takes a lock named after a digest of the page, so a second launch brings the first window forward. It ends when its window closes, WebKit's content process dies or the app that opened it is gone.
- Before a page loads, the helper opens an inert document under the same rules and asks WebKit whether the origin is opaque, storage and cookies are refused, and peer connections and media devices are missing and the clipboard is refused, also in a new frame. If any answer is wrong, or a required WebKit switch cannot be found, no window opens.

- A page in a window can copy and cut after a click, as in Werk. `navigator.clipboard` refuses each use, as in Werk. A check acts as if a click had happened, so there the clipboard commands do nothing.
- A right-click on selected text, a link or a field offers only **Copy**, **Copy Link** and **Paste**. WebKit's other items load, download or look something up. Werk also offers **Save page as…** on the rest of the page. This window does not.
- On macOS 27 a page can play `data:` and `blob:` media and load playlists, as in Werk. A playlist or a movie can refer to another address. In a probe on macOS 27.0.1, such a file reached a loopback listener only without both the content policy and the empty list of network hosts. Either one stopped it. Older systems were not measured, so there `media-src` admits only the bundle, and these files are left out of it.
- The helper also ends the page's process when it closes. That is a precaution. On macOS 27 the hostile page test passes without it, because WebKit ends the process by itself.

The guards use six private WebKit names: `_features`, `_setEnabled:forFeature:`, `_isEnabledForFeature:`, `_setAllowedNetworkHosts:`, `_dnsPrefetchingEnabled` and `_webProcessIdentifier`. Nothing public turns off peer connections, closes the socket that `<link rel=preconnect>` opens or says which process serves a page. macOS 27 no longer lists `DNSPrefetchingEnabled` among its features. It has only the property `_dnsPrefetchingEnabled`, which reads off, and setting it changes nothing. The helper checks that it exists and reads off. This does not prove that WebKit looks up no name. The other five exist in the WebKit source for macOS 15, the oldest supported system.

The test `WebKit end to end runs a hostile page's scripts…` needs a Mac. It tries each escape from inside a page and checks a loopback listener for connections.

## Trust boundaries

- The host resolves only the adjacent `bloodywerk-webpanel` executable and rejects symlinks and group or world writable files. The helper runs with a minimal environment in a private directory under the app's platform data root. It exchanges bounded JSON on stdin and stdout. A private Unix socket carries tab RPCs with same-user peer checks, directory and socket permissions, deadlines and a single server lock. Each request is validated at both ends.
- Project preview accepts one inline HTML string, up to 1 MiB within the host's encoded RPC limit. It has no base URL or access to project files, links, network resource loading or the tab service. Its one-shot renderer creates a nonpersistent WebKit data store. There is no script bridge or evaluation interface.
- Web documents also render offline. The markup pass rebuilds an allowlist of passive HTML and SVG, preserves text, inline styling and inline raster images, and removes scripts, forms, frames, event handlers, file references and automatic navigation. WebKit enforces a restrictive content security policy, content blocker and navigation delegate. Media playback, AirPlay, JavaScript and automatic windows are disabled. The view receives an in-memory page with opaque link indices. A user link activation returns its index to the helper for a separate validated navigation.
- Only an explicit browser navigation, history action, reload or page link gesture can start network work. A supervised fetch process issues anonymous HTTP(S) GETs. Each hop validates its URL, resolves once and pins the numeric destination. Curl receives its URL via stdin, with config files, proxies, credentials and automatic redirects disabled. The helper verifies the connected peer, follows at most eight redirects and refuses HTTPS downgrades. Public requests require globally routable results and ports 80 or 443. Loopback is limited to `localhost`, `127.0.0.1` and `[::1]`. Requests and redirects cannot move between public and loopback destinations. Only an explicit new navigation can change that choice.
- Main responses are limited to 1 MiB. A page may include up to twelve same-origin stylesheets or raster images, pinned to the main response's address, each at most 512 KiB with 2 MiB of inserted markup. Assets do not follow redirects or load recursive imports. Cross-origin images, remote fonts, scripted applications, login sessions, downloads and media are unsupported. For a public page, `browserLaunch` supports an explicit handoff to the system browser. No browser profile or cookies are imported.
- Without the helper, the host retains the portable address-history and system-opener fallback. Loaded-page thumbnails and static previews report that the macOS helper is required.

The upstream references are Werk's `apps/desktop/src/main/browser.ts` and `packages/protocol/src/host-api/ipc.ts`. This implementation covers the user-facing browser methods and the local static project-preview extension. It intentionally exposes no agent page control, DOM access or desktop capture.

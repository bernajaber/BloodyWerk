# Native desktop UI verification

Run this check with the Blood desktop and its sibling worker built from the same revision. It creates a temporary project, operates a native offscreen window, launches the real desktop twice and saves reviewable evidence. It uses a private loopback model and requires no provider credentials, accessibility permission or display capture.

For matching runs against the pinned hidden Werk renderer on Apple Silicon, use the [paired desktop check](../tools/uipair/README.md).

## Run on macOS or Linux

From the repository root, after the normal desktop build and platform setup, use the pinned compiler on your path. On Linux keep the regular build environment, including `BLOOD_CC` from the repository's wgpu setup. Use Mesa lavapipe as in the existing Linux smoke test.

~~~
blood --frozen test apps/desktop -k 'UI evidence'
blood --frozen build desktop.ui_evidence.main --dev -o build/bin/verify-ui
build/bin/verify-ui "$PWD/build/bin/BloodyWerk"
~~~

For an existing macOS application bundle, pass the absolute executable path inside it.

~~~
build/bin/verify-ui "$PWD/dist/BloodyWerk.app/Contents/MacOS/BloodyWerk"
~~~

## Run on Windows x64

Follow the [Windows build prerequisites](../packaging/windows/README.md#build-from-source). From a checkout with LF line endings, run the Windows regression job in PowerShell 7.4 or newer.

~~~powershell
pwsh -NoProfile -File ./scripts/windows/ci.ps1
~~~

The regression build uses the same pinned UI bootstrap for the desktop and `desktop.ui_evidence.main`. CI runs the verifier from the repository root before packaging. To repeat just the UI check after a successful regression build, run the following from the root.

~~~powershell
& ./build/windows/verify-ui.exe (Resolve-Path ./build/windows/bin/BloodyWerk.exe).Path
if ($LASTEXITCODE -ne 0) { throw 'Native desktop UI verification failed.' }
~~~

The verifier selects WARP on Windows. Linux uses the installed lvp ICD when available. Each platform needs a working Blood UI backend. A failed desktop launch, renderer error or missing screenshot fails the check. Cross-compiling the target only checks build compatibility. The [Windows protocol comparison](windows-parity.md) runs separately and gives no credit for UI checks.

## Reading the evidence

Each invocation prints a new directory under `build/ui-evidence/<run-id>/`. In CI, collect `build/ui-evidence/` on both success and failure, with separate artifact names per platform. Keep the command exit code as the gate. In a reused workspace, use the printed directory for the current result.

- `README.md` is a review index with a verdict, completed checks and ordered screenshots.
- `report.json` records the platform, status, current or failed step, native event count and image measurements. A report still marked `running` is incomplete.
- PNGs labelled **Desktop executable** come from `BloodyWerk --offscreen-snapshot`, using the production startup loop. The first opens the project and the second reopens the saved thread without a light-mode override.
- PNGs labelled **Native event runner** come from the verifier's own offscreen window. Each has a `.controls.json` file with the current dialog, buttons and fields, their logical bounds, keyboard focus and enabled state. The action is the view's declared click label. A blank semantic name stays blank. Clicks require an unambiguous enabled target and a matching hit test in the presented layout. Frames 24, 27 and 30 each use a fresh window and fresh desktop state in this runner.
- A handled failure records its step and attempts to save the last frame if the window is open. Use that frame for diagnosis only.

The `close` folder has its own report for the check that closes the app during a reply. A second process of the verifier runs the production loop of the app, from startup to shutdown, in an offscreen window. A script types a message, sends it and posts the quit event after part of the reply is visible. The check then reads the saved thread and opens it again with the supplied desktop executable. The message must be there and the turn must be interrupted. The script replaces the keyboard and the window button, so this does not check how the operating system delivers a quit. The program that closes is the production app loop inside `verify-ui`, not the BloodyWerk file. The reopening uses the BloodyWerk file.

The image checks decode the PNG, bound its dimensions and aspect ratio, check opacity and the expected broad palette, and require foreground in several regions. Adjacent checkpoints with the same viewport within one runner must change more than a caret blink. The report gives the fraction of changed pixels per million using a 32-level channel tolerance. The same conversation must also have a substantial luminance change across dark and light modes. These checks tolerate different fonts, antialiasing and icon glyphs. Review the images for clipping and visual details.

## What the results cover

The [Werk source pin](../upstream/werk.rev) identifies the historical reference. Test names below are relative to upstream `apps/desktop/test/`. The feature guides are in `.agents/skills/verify-werk/features/`. The frame names refer to the review index. These references identify the behavior being checked and the differences that still need independent verification.

| Pinned reference | What to inspect in Blood | Limits of this check |
| --- | --- | --- |
| `nav-history.test.ts` lines 26–100, `tabs-and-panes.md` line 24 | Frames 04–07, 12–14c and 21. Back and Forward restore a search result, an edit and independent drafts. Changing destinations after Back drops the forward branch. Focus can move to another visible pane without consuming Forward. | Navigation remembers up to 100 places in a running window. The saved layout restores selection across launches. Each new window starts with both toolbar arrows disabled. On macOS and Linux, the controls in frames 27–29 show Back becoming available after switching tabs, then Forward after returning to the second tab. |
| `app-keys.test.ts` lines 20–81, `panel-shortcut.test.ts` lines 23–46, `shortcut-catalog.test.ts` lines 235 and 378 | Frames 02a–03, 12a and 14a–14c. Toggle the sidebar by key and pointer, isolate modal shortcuts and use the palette and Settings. Command+E or Control+E focuses thread search. Type a partial title and press Return to restore the pinned conversation and its draft. Back returns to Chat. Command+Shift+E or Control+Shift+E opens Files beside the draft. Forward returns to Settings. Back restores both panes. | Scene tests cover extra modifiers, numbered workspace shortcuts and tab switching. Physical side buttons and the entire keyboard catalog require separate checks. |
| `fill-draft.test.ts` lines 6–26, `join-drafts.test.ts` lines 9–27 | Frames 05–09. Edit a Unicode line, restore its unsaved preview, save the file and reference it through a context menu without losing the draft. | This exercises preservation and separation. It does not check upstream draft merging, duplicate suppression or attachment overflow. |
| `send-key.test.ts` lines 38–64, `composer-and-transcript.md` lines 13–14 | Frames 02, 09–11, 14b and 17–20. Split and rejoin lines with Shift+Enter and Backspace. Send with Return, select ⌘Enter or Ctrl+Enter in Settings, then relaunch. Return inserts a new line, a pointer sends both lines and the chosen shortcut sends after Stop. | The native preference is stored through workspace view state. Browser storage and unavailable storage are outside this run. |
| `composer-and-transcript.md` lines 124–148 | Frames 08a–11 and 18–20. Reject a malformed endpoint, move focus with Tab and Shift+Tab, select read-only access and preserve a mid-word caret across streamed output. Verify the exact last message in each request. | The guide expects a Continue button. The native check sends a new prompt after Stop and verifies the saved cancellation. It does not invoke a Continue action. |
| `thread-nav.test.ts` lines 12–32, `sidebar-threads.md` lines 28–32 and 62–64 | Frames 11a–13 and 15–16. Rename a thread, pin it through secondary click, switch between drafts and reload the pinned conversation. | Selection uses the pointer and history. Arrow-key clamping and stepped sidebar focus are separate upstream behaviors. |
| `theme.test.ts` lines 15–149, `accessibility.md` lines 48–49 | Frames 13–17. Change the palette in place, check persistence on launch, shrink to 740 × 508, type in the focused composer and grow the window. | The measurements are broad palette and content checks. They do not establish contrast compliance, assistive announcements, custom themes or semantic color-role parity. |
| `pane-layout.test.ts` lines 88–99, 172–185 and 498–508, `tabs-and-panes.md` lines 7–20, 37–47 and 61–67 | Frames 21–25. Open a file beside Chat, type in the correct pane, resize with Shift+Right and a pointer drag, pin the file and dock it below Chat. A fresh runner window restores the size, dock and pin. Reopen the file and close the last file tab. | The two-pane check uses Blood's own toolbar and workspace view state. The saved file requires an explicit click to reload its contents. |
| `pane-layout.test.ts` lines 52–68, `nav-history.test.ts` lines 37–86, `tabs-and-panes.md` lines 12–24 and 61–62 | Frames 26–29 on macOS and Linux. Place Terminal above Chat on the left. Give two browser tabs the full-height right pane, mark the first and select the second. Drag the divider 48 points and reload. Check the three rectangles, address focus, selection, color and saved width. Move focus to Chat, select the first browser tab and use Back to restore the second. | The worker saves and reloads the layout. The verifier supplies synthetic terminal and browser inventories. It starts no shell or browser helper, and sends no web requests for these tabs. Windows skips these four frames. |
| `archived-thread-bar.tsx`, `archive-time.ts`, `agent-tab.tsx` lines 108–131 and 430–440, relative to the renderer source | Frames 30–34. Read an archived conversation under its strip, in light and dark mode. Check Restore, Fork and Delete, the question before a deletion, and the archive window in Settings. | The verifier does not start the cleanup, so it deletes nothing. Windows skips these five frames. |

The deterministic Blood tests selected by the `UI evidence` filter run without a desktop process. The [thread switcher tests](../apps/desktop/command_switch_tests.blood) check result ordering, keyboard focus and nested workspace lists. The [notification tests](../apps/desktop/attention_routes_tests.blood) follow the bell, the next unread shortcut and the toolbar arrows between independent drafts. The [history tests](../apps/desktop/nav_history_tests.blood) also cover repeated destinations, moving visible tabs over other panes, closed tabs and the 100-place limit. The [input focus tests](../apps/desktop/pane_focus_tests.blood) simulate opening a shell and two browser tabs with owned metadata. Use the full desktop test suite for these additional checks. Their UI scenarios use the real desktop reducer and layout with an in-memory shell and outline text. The separate verifier uses the native renderer, window event queue, production views, keyboard routing, worker bridge and local CLI. It supplies a loopback HTTP server with scripted streaming bytes and a fresh temporary home, profile and checkout. It clears inherited service settings, restricts worker requests to the fixture and skips external host actions. Only pass a trusted desktop and worker.

The model sends one fragment and withholds the remaining bytes until the UI has presented a partial reply. In the second turn, the server keeps the socket open while the verifier clicks Stop. Refresh must reload the cancellation from disk before a third message can complete. The verifier never sends input to a user's desktop. It uses Blood's primary-modifier event, which corresponds to Command on macOS and Control on Windows and Linux.

The report declares `paired: false`. No upstream executable or TypeScript test runs here. The checks exercise Blood's own shortcut mapping and native input events. They do not verify physical keyboard translation, OS menus, screen readers, system clipboard or picker behavior, native window-manager gestures, the complete pane and shortcut catalog, or pixel equivalence with Electron. Unsent drafts are checked across in-session navigation only. A paired result requires independent runs of both applications on matched inputs and a separate comparison.

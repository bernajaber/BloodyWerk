# BloodyWerk desktop

The native Blood window runs the same `werk` worker as the command line. It sends request arguments over stdin and reads the worker's responses and streaming events. Keep the worker and its helpers next to the desktop executable. For development, `BLOODYWERK_CLI` can point to an absolute path to a trusted build of `werk`.

BloodyWerk keeps its own profile on normal launches. To move a legacy n8n Loop or Rokura installation to the Werk folder, see [Werk data migration](USER_DATA.md).

## Start a disposable workspace

On Apple Silicon, run the following from the repository root. The commands create a new project and a separate state directory. A real model turn can still use credentials inherited from the environment.

```sh
./scripts/build.sh desktop
trial=$(mktemp -d)
mkdir "$trial/project"
BLOODYWERK_HOME="$trial/state" build/bin/BloodyWerk --project "$trial/project"
```

Use **Choose model** in the composer to select a [provider](../../packages/models/README.md). Open the command palette with Command+K on macOS or Control+K on Linux and Windows. Type a view, thread title, workspace, worktree or status such as “waiting”. Use the arrow keys to highlight a match and Return to open it.

To search conversations directly, press Command+E on macOS or Control+E on Linux and Windows. The current workspace appears first. Choose the **more** row to see the rest of a workspace’s threads. Escape returns to the previous list. To move through waiting, failed or unread conversations, choose **Next unread thread** or press Command+J on macOS or Control+Alt+J elsewhere.

On macOS, [voice input](../../docs/voice.md) requires activation in Settings and confirmation for each recording. Review the transcript in the composer before sending it.

The packaged app opens `werk://` and `loop://` links. An `import` link downloads a thread from DevHub and shows its preview. An `mcp/install` link fills in a new connection. Each one waits for your confirmation. If the app is already open, a second launch gives its links to the open window, which comes forward and ignores the other options. The window keeps an `mcp/install` link in memory until you decide, so closing the app before that forgets it. On Linux and Windows, a second launch without a link also shows the open window. Windows does not register these links yet, so pass them as an argument.

| Launch option | Behavior |
| --- | --- |
| `--project DIR` | Open a local folder. An absolute path also works as a positional argument. |
| `--thread ID` | Select a thread from this profile. |
| `--page NAME` | Start on a named view, such as `Files`, `Search` or `Settings`. |
| `--light` | Start with the light palette. |
| `--smoke` | Exit once startup requests settle. A startup error produces a nonzero exit code. |
| `--snapshot FILE.png` | Run the smoke check and save the window image. Linux uses an offscreen surface for this option. |
| `--offscreen-snapshot FILE.png` | Run the same startup check in a headless window and save the result. |

The app opens once for each data folder. A second launch with the same `BLOODYWERK_HOME` says that the app is already open and quits. macOS shows an alert, and the other systems print the message. On macOS, a launch with a link gives it to the open window, and an alert appears only if that window does not take it within a few seconds. Copies with different folders run side by side, and `werk` in a terminal keeps working. If the app cannot lock the folder, it prints the reason and quits. Smoke and snapshot modes don't take the folder.

## Guided setup

On macOS and Linux, choose **Guided setup** on the welcome screen before opening a workspace. Pick a style, then connect a provider or continue without one. The model catalog labels a recommended model. You review selections before saving them. A connected provider outside Anthropic, OpenAI and Google also gets a separate default-model step.

Choose **Check other apps** to scan local settings for connections, projects and skills. The Import step appears only when the scan finds new items. Selecting a source app checks its new connections, skills and up to five recent workspace folders. Adjust the selection and review it before importing. Cloud hosts skip the local scan.

In **Providers**, open a model to change its context limit. Choose an adjacent preset or type a custom token count. Clear the field to use the full window. Bifrost model details show which provider receives the request. For a custom model, leave all four prices blank to clear pricing or enter both input and output rates. Cache rates are optional.

Paste an API key into a new Anthropic, OpenAI, Google or OpenRouter connection and the form switches to the provider the key belongs to. A custom server, a Bifrost gateway or a form with an edited address stays as it is.

## Appearance

On macOS and Linux, open **Appearance and mods → Appearance** to pick a theme and file icon pack. **Light** and **Dark** keep their setting when the computer changes appearance. On macOS, **System** follows the application appearance. A theme that supplies just one color mode temporarily overrides the preference. Other windows read a saved preference when you return to them. A failed save leaves the choice in effect for the current session.

A theme applies as soon as you select it. The host then keeps the choice. If the host refuses, the window shows an error and keeps the theme until it reads the settings again. Opening Customize does not change it. If a color mode cannot be saved and another window changes the saved mode, this window uses the saved mode.

The desktop keeps a private copy of the last color mode and theme in `window-theme.json` in the local profile. The first frame uses this copy. The answers of the host replace it. Smoke and snapshot modes ignore this file.

On macOS, the desktop follows the system events for appearance, reduced motion and increased contrast. It reads a change immediately, also in a window without focus. No event reports VoiceOver, so an active window looks for it every two seconds. With reduced motion, a jump to a message scrolls to it and shows no mark.

**Open themes folder** prepares missing examples. Each theme folder can contain a `theme.css` file with native color overrides. Hex colors, CSS color names, RGB, OKLCH and two-color sRGB mixes are supported. Use `--color-attention-ink` for text and `--color-primary` for artwork. Use `--color-floor-hover` for hover and `--color-selected` for selected controls. A theme can set `color-scheme` to `light` or `dark` to lock the mode. Selected packs reload when you return to a local window. Use **Refresh** to rescan all folders after editing.

File and attachment lists use the selected pack’s static SVGs. Exact filenames take priority over compound extensions and then generic file icons. If an open-folder icon is missing, the closed-folder icon is used. A removed pack falls back to the built-in symbols and can be restored with **Refresh**.

## Working across views

In **Files**, right-click a file or folder. **Copy Tree Path** keeps the workspace folder label. **Copy Relative Path** removes that first segment for nested items. **Copy Path** requests the full local path when available and falls back to the displayed tree path for remote workspaces.

A subagent works under its conversation's approval policy. It can read the workspace and edit files, and it can't run commands or use connected services. Where the conversation would ask before a file change, the subagent asks too. Its card appears in the same conversation with **Asked by a subagent** and the task's name. Parallel subagents ask one at a time. A declined change is not made, and the subagent continues without it. Stopping the conversation also stops a waiting subagent. These cards allow one change at a time and don't offer to save a rule. Subagents stay read-only in read-only conversations, reviews, routines and bot work, and when the `subagentAccess` setting is `read-only`.

If the app is killed during a turn, the worker of that turn can go on. Once it ends, the open app records the turn as interrupted if it has no end. An approval that is still open when the app closes ends with its turn. At the next launch the conversation shows the turn as interrupted, the action did not run, and the card can no longer be answered. Queued messages and drafts stay and wait for you. A running turn that a crash cut off is also shown as interrupted.

When **Browser** covers Chat, a question can appear directly above the browser. Choose **Open chat** to review other requests and approvals. Closing **Usage** returns to the rail page you opened it from. Opening another rail page or switching threads clears that return destination.

In **Skills and servers**, open a server to inspect granted tools. On a large tool list, search names and descriptions or choose a subject group. The Read or Write label shows the saved grant. The icon is a hint based on the tool name.

In **Issues and planning → Projects**, choose **Catch up** to see a local project's questions and outcomes. Matching prompts share a card, and each recipient has a separate **Open chat** button. Review and answer in that thread. **Resume thread** selects the last idle conversation or a previously read one. Merged pull requests come from the project's cached checkout results. Open **Pull requests → Worktrees** to refresh those results.

## Window position

On a normal launch, the desktop starts at 1280 × 820 logical points or restores the last window from `window-bounds.json` in the local profile. On Apple Silicon, the desktop keeps windows spanning connected displays, fits a stranded window into the nearest available work area and restores the last zoom choice. Minimizing or entering full screen leaves the previous normal frame intact. Smoke and snapshot modes ignore this file.

Other hosts restore the size and use the active display’s work area. Positioning depends on the window manager, and native zoom restoration and multi-display detection currently require Apple Silicon. A missing, invalid or read-only state file never prevents the app from opening or closing.

## Keyboard, voice and suggested prompts

Open **Settings → Keyboard shortcuts → Keyboard map** to search key combinations or choose a keyboard layout. On macOS and Linux, enable **Vim-style navigation** under **Appearance and mods → Keymap**. Press Escape in the composer for normal mode. Press **g** then **t** to change tabs, **Space** twice for the command palette or **i** to write.

When voice input is enabled, the waveform in the toolbar opens a local review panel. Try “switch pane” or “read this tab”. You can also type a [structured request](../../docs/voice.md#review-local-actions) to read another open tab by name or ID. Each desktop operation needs confirmation. File and terminal excerpts come from the tab's loaded buffer. Switching the workspace or changing the selected tab can invalidate a review.

To request follow-up ideas, enable **Prompt suggestions** in Settings and approve the displayed model. After an answer, the app can share recent conversation text with that provider. Usage may cost extra. Press **Tab** or **Right Arrow** in an empty composer to accept a suggestion as an editable draft. Choose **Stop automatic suggestions** to revoke access.

## Workspace images and unsaved edits

Open **Workspaces**, edit a workspace and select **Workspace settings**. Search icons by name or keyword. For example, “git branch” finds the branch icon and “delete” also finds the trash can. The picker starts with the original 40 workspace icons. Scroll near the bottom to reveal another 96 choices or use the arrow buttons to change pages. With an icon focused, use the arrow keys to move through the grid and press Enter or Space to choose it. Starting a search returns to the top. Older Lucide names still resolve to their current drawings.

Paste an emoji into the search field to use the first emoji in the text. The shuffle button pairs an original icon with a vivid color. You can also choose any of the 16 swatches yourself.

Choose a local PNG, JPEG, WebP or GIF, or use **Paste image** to read a PNG from the clipboard. The editor accepts one raster image up to 8 MiB and 12 megapixels, with a maximum of 16,384 pixels on either side. It creates a static PNG up to 128 pixels on its longest edge. Simple static SVG files up to 64 KiB keep their vector data. Scripts, external references, styles, transforms and unsupported shapes are refused. The local file path stays out of the workspace record.

**Restore icon** returns to the original image or glyph. **Remove image** keeps the underlying glyph and color. **Clear** removes the icon. Choose **Done** and **Review** to inspect the draft before saving. A changed workspace is checked again before the update. If you leave the editor with unsaved changes, **Keep editing** preserves them. Undoing all edits clears the prompt.

The workspace list and sidebar share up to twelve image slots. The list gets priority when both are open. An image stays in memory while either copy is visible and has a slot. Changing an image releases its old texture. A damaged image or a tile waiting for a slot shows the workspace initials.

## Link and page previews

Right-click a supported GitHub, Linear or Plain link in chat and choose **Preview Link** to request a card. **Copy Link** copies the original destination. A preview can contact a [configured provider](../../packages/platform/README.md) or an authorized read-only connector. Closing the menu detaches that viewer from any in-flight request. Switching workspaces cancels obsolete lookups. An observed change to the signed-in account clears displayed saved pages, pending renders, link cards and their in-memory cache. Windows supports HTTPS and authorized HTTP connectors. Local command connectors require macOS or Linux.

Choose **Read** on a saved page for a text preview of up to 200,000 characters. On Apple Silicon with the WebKit helper installed, choose **Preview page** for an inline canvas or **Preview** with the page label for a saved build. The image includes up to 1 MiB of HTML. Scripts, external stylesheets and linked files stay disabled. The separate file link opens project source. A saved build can survive subsequent edits or deletion of the project file.

## Account sync

On macOS and Linux, open **Account**, verify the HTTPS server and sign in through the browser. For a one-time transfer, choose an upload or download and review the destination. For continuing two-way transfers, select **Background sync**, review what will be shared and choose **Turn on sync**. Signing in alone keeps the workspace local. A profile created before the sync engine that never completed its first sync may require a fresh sign-in.

The Account page shows progress, the last sync time, retry delays and pending conflicts. If a conversation changed on both devices, look for its **(cloud conflict)** copy beside the original. To pause future transfers, turn off the switch or select **Stop background sync**. Already committed changes remain. Signing out removes the authorization.

While enabled, sync runs across page changes and resumes after reopening the app. Smoke and snapshot modes leave the background worker disabled. Read [the storage and privacy details](../../packages/remote/SYNC.md) before sharing a profile.

## Chat and workspace panes

When a tool starts a thread or sends a message, its card follows the thread’s current title, workspace and status. Choose a local thread to open it. A queued message waits for that thread’s current turn to finish. Once it arrives, choose the sender beside **From** to return to the message card. Each direction briefly highlights the matching message when it’s in recent loaded history. **Tool details** shows the original call separately.

In an open local conversation, type `/btw` followed by a question to ask for a read-only answer alongside the main turn. The command accepts mixed case and multiline text. A bare `/btw` stays in the composer until you add a question. Side questions accept text only.

Choose **Split view with chat** to keep a conversation beside Files, Search, Changes, Terminal or Browser where available. Use **+** in a strip to add a view to that group or choose an edge to split it. You can also drag a tab to the center or edge of another pane. Drag the divider to resize, use the arrow keys when it has focus, or double-click to balance the two sides.

In a narrow window, Files, Search or Changes can move from the right of Chat to the bottom. Hide the sidebar with **Command+B** on macOS or **Control+B** elsewhere to make room on the right. Dragging the horizontal divider while the panel is below Chat saves that height separately from the wide split. Explicit bottom, top and left docks keep their positions. Terminal, Browser, artifact and nested groups keep the layout you chose.

Use Command on macOS or Control on Linux and Windows with **T** to open **New artifact**, **D** for a split to the right, or **Shift+D** for one below. Search for an open tab, a completed artifact or a new view. A temporary picker disappears on relaunch. Selecting **New terminal** or **New browser** explicitly creates a session on supported platforms.

From Chat, press **Command+Shift+E** on macOS or **Control+Shift+E** on Linux and Windows to show Files alongside your conversation. Press the same shortcut to close the empty explorer. Your draft and the Forward destination stay available.

**Back** returns to the tab you covered, even if you picked a tab in another group. Moving focus between visible panes keeps **Forward** available. The toolbar skips closed tabs and deleted threads. An arrow dims when no destination remains in that direction. Navigation remembers up to 100 places in the current window.

In a split, selecting a file or comparison reuses a clean preview in the target group. Look for the eye icon. To keep a tab while browsing, Command-click on macOS or Control-click on Linux and Windows. You can also right-click its tab and choose **Keep this preview**. Editing a file, adding review notes, pinning a tab or assigning a color protects the document.

On macOS, the back and forward buttons of a mouse operate the same history as the arrows in the title bar. The UI toolkit does not report these buttons on Linux and Windows.

Right-click a tab to pin it or set its color. Pinned tabs appear first. Closing the selected tab returns to the previous tab in its group if it is still open. A second close chooses a neighbor. **W** with Command or Control leaves pinned tabs open. Hiding a terminal tab keeps its shell running. Use **Close terminal** in the terminal panel to end it.

A conversation stays visible while Chat is at the front of any group in the focused window. Covering it with another tab or switching away from the window lets new activity set the unread badge. Returning to visible Chat clears the badge.

The thread remembers its groups, proportions, selection, pins and tab colors. Restoring the window lists existing terminal and browser tabs for that thread without starting a shell or navigating to a URL. Choose **Reopen file** on a restored document or **Reopen comparison** on a saved diff to request its contents. If the comparison name was too long to save, select it again in Changes.

On macOS and Linux, a connected window can receive `werk_panes` requests from a local model turn. The [host](../../packages/host/pane_context.blood) selects a window and supplies the layout. The [renderer](renderer.blood) checks the window, thread and active tab before applying a request. A request for a known inactive thread can be acknowledged and held in memory until that thread reopens. Closing the window drops unapplied requests.

- Files resolve through the host's workspace lookup. A requested line is highlighted. Unsaved file buffers survive switching views within the running app.
- Artifacts come from completed versions in the selected conversation. Opening an artifact does not launch an external web page.
- Browser requests with a URL require approval for that URL and a macOS browser helper.
- A temporary pane normally closes at the end of the turn. Choose **Keep this tab open** to retain it. Editing the file, changing the dock or dragging the divider also retains it.
- A request can address an existing pane, move an owned terminal tab or split a group. The renderer protects Chat, terminal termination and unsaved file edits. Windows uses manual panes without the model-driven renderer.

## Model costs

Hover over a turn’s cost or a subagent group’s cost to see how much your subscription covers. Select it to keep the explanation open. A turn total already includes the subagents it started. Expand **Tool details** for an individual subagent’s cost.

A **plan** amount estimates the cost at API rates and carries no extra charge. **Plan + API** includes both the estimate and separately billed calls. **Estimated** means the model lacked a specific rate for some tokens. **Partial** means some calls had no recorded price. A known zero appears as **$0.00**. A turn with no known prices shows no cost.

Select the usage total beside the composer to see the **Usage** page. Filter the report by project, bot, model or activity. Choose **Token details** to inspect input, output, cache reads and cache writes.

## Move files and folders

In **Files**, choose **Manage files and attachments**. On macOS and Linux, drag an entry onto a folder or **Parent folder** to review a move. Check both paths and confirm. Refreshing the listing or changing the filter cancels a pending drop. Save open edits and clear draft references before moving a file or its parent folder.

**Files** and **Changes** pick up edits that a terminal or another app makes. For an open page the desktop starts one `werk --desktop-watch` child, which uses the host's folder and checkout watches. The child looks at the project every 250 milliseconds. In a large project it looks less often, and a change can take up to about 4 seconds to show. Changed folders are collected for 100 milliseconds, and each listed folder that changed is read again. A checkout change is reported after 125 milliseconds, then at most every 3 seconds, and every 6 and 10 seconds while the checkout keeps changing. Both lists of **Changes** are also read once a minute, with or without the child. The checkout is watched only while the window shows. A covered or minimized window on macOS, or one without the focus on other systems, catches up when it shows again. The child ends one minute after both pages close. If the watch cannot start, the window looks at the listed folder every 4 seconds. On Windows it always does, and **Changes** has only the refresh of each minute. An open file and its unsaved edits stay as they are. Settings saved by another copy of the app are also read, after any open dialog closes.

## Edit Markdown

Choose **Edit** in a Markdown preview to work one block at a time. Use the arrows to move through the document. The toolbar changes headings, lists, quotes and code blocks. You can also move or duplicate a block, insert a paragraph and check off tasks. Edit the selected lines directly above the live preview. HTML and scripts stay inert.

**Source** shows the same buffer in pages of 80 lines. Use it for long blocks or documents above the block editor's limits. **Done** leaves editing mode and **Save** writes your changes after checking the original file for edits on disk. Copy your draft before reloading if a conflict occurs.

## Review patches

In **Code review**, open **Files** and choose **Show patches in the file list**. A wide window can show the old and new lines side by side. Select a line range to open the full file and comment on that side of the change. The list previews the first six edits per file and marks shortened excerpts.

Nearby patches open first. As you stop scrolling, the review prepares more patches in the background. It keeps a file with a draft open and releases distant editors when space runs short or the view stays hidden.

## Verify a build

After building the desktop, run the unit tests and the live integration fixture from the repository root.

```sh
.local/toolchain/blood --frozen test apps/desktop
.local/toolchain/blood --frozen build desktop.verify.main -o build/bin/verify-desktop
build/bin/verify-desktop "$PWD/build/bin/werk"
```

The [fixture](exercise.blood) creates a private profile and checkout. It serves model responses on loopback, runs the supplied worker and checks streaming, a question and answer round trip, cancellation, editing and layout restoration. On macOS and Linux it also exercises Git in a repository with no remotes, a real terminal, and active and background pane requests. On those systems it also starts several copies of the app on temporary folders. It needs no model account or microphone access.

To check a packaged macOS build, pass the absolute path to `dist/BloodyWerk.app/Contents/MacOS/werk` to the same fixture. Platform-specific startup checks live in the [Linux](../../scripts/linux/smoke.sh) and [Windows](../../scripts/windows/smoke.ps1) smoke scripts.

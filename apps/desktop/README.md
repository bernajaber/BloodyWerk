# BloodyWerk desktop

The native Blood window runs the same `werk` worker as the command line. It sends request arguments over stdin and reads the worker's responses and streaming events. Keep the worker and its helpers next to the desktop executable. For development, `BLOODYWERK_CLI` can point to an absolute path to a trusted build of `werk`.

## Start a disposable workspace

On Apple Silicon, run the following from the repository root. The commands create a new project and a separate state directory. A real model turn can still use credentials inherited from the environment.

```sh
./scripts/build.sh desktop
trial=$(mktemp -d)
mkdir "$trial/project"
BLOODYWERK_HOME="$trial/state" build/bin/BloodyWerk --project "$trial/project"
```

Use **Choose model** in the composer to select a [provider](../../packages/models/README.md). Open the command palette with Command+K on macOS or Control+K on Linux and Windows. The palette lists the views available on the current platform.

On macOS, [voice input](../../docs/voice.md) requires activation in Settings and confirmation for each recording. Review the transcript in the composer before sending it.

| Launch option | Behavior |
| --- | --- |
| `--project DIR` | Open a local folder. An absolute path also works as a positional argument. |
| `--thread ID` | Select a thread from this profile. |
| `--page NAME` | Start on a named view, such as `Files`, `Search` or `Settings`. |
| `--light` | Start with the light palette. |
| `--smoke` | Exit once startup requests settle. A startup error produces a nonzero exit code. |
| `--snapshot FILE.png` | Run the smoke check and save the window image. Linux uses an offscreen surface for this option. |

## Chat and workspace panes

Choose **Split view with chat** to keep a conversation beside Files, Search, Changes, Terminal or Browser where available. Drag the divider to resize. The dock control cycles through the four edges. The thread remembers its workspace view, dock and divider position. A restored layout does not automatically navigate to a URL or execute a shell command.

On macOS and Linux, a connected window can receive `werk_panes` requests from a local model turn. The [host](../../packages/host/pane_context.blood) selects a window and supplies the layout. The [renderer](renderer.blood) checks the window, thread and active tab before applying a request. A request for a known inactive thread can be acknowledged and held in memory until that thread reopens. Closing the window drops unapplied requests.

- Files resolve through the host's workspace lookup. A requested line is highlighted. Unsaved file buffers survive switching views within the running app.
- Artifacts come from completed versions in the selected conversation. Opening an artifact does not launch an external web page.
- Browser requests with a URL require approval for that URL and a macOS browser helper.
- A temporary pane normally closes at the end of the turn. Choose **Keep this tab open** to retain it. Editing the file, changing the dock or dragging the divider also retains it.
- The window supports chat and one workspace pane. It can move an owned terminal pane. Close the shell directly from Terminal. Requests for additional splits, mod tabs or secondary artifact pages are unsupported. Windows currently uses manual panes without the model-driven renderer.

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

The [fixture](exercise.blood) creates a private profile and checkout. It serves model responses on loopback, runs the supplied worker and checks streaming, a question and answer round trip, cancellation, editing and layout restoration. On macOS and Linux it also exercises Git in a repository with no remotes, a real terminal, and active and background pane requests. It needs no model account or microphone access.

To check a packaged macOS build, pass the absolute path to `dist/BloodyWerk.app/Contents/MacOS/werk` to the same fixture. Platform-specific startup checks live in the [Linux](../../scripts/linux/smoke.sh) and [Windows](../../scripts/windows/smoke.ps1) smoke scripts.

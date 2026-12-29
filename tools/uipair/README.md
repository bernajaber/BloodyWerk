# Paired Werk desktop check

Run `./tools/uipair/run.sh` from the repository root on Apple Silicon macOS with a login session, Git, the macOS developer tools, `sandbox-exec` and Homebrew `node@24` with Corepack. No screen capture or accessibility grant is needed. Source and dependency downloads require network access during setup.

The launcher checks the pinned Werk commit and tree against [the upstream manifest](../../upstream/werk.rev), archives that commit into a new temporary directory and installs its frozen desktop dependency graph. It runs only the stock Electron and embedded Postgres installers after the script-free install. All Blood builds and tests and the GUI run use [the shared build queue](../../scripts/build-queue.sh). To use the launcher from a newer checkout, set `BW_UI_PAIR_QUEUE` to its absolute path. The script builds matching development binaries, runs the GUI comparison and removes both temporary homes.

## Read the result

The command prints the path to a local `build/ui-pair/werk-ui.*/README.md` with side-by-side application frames. The adjacent `report.json` includes the measured controls, selected tabs, focus, frame hashes, changed pixels and test provenance. [The recorded run](observed.md) is the shareable text summary. Keep images, temporary profiles, setup output and raw logs local.

| Exit | Meaning |
|---|---|
| 0 | All 23 pairs were captured and the measured states agreed. |
| 3 with a report | Both sequences completed. The report lists observed differences. |
| Other failure | Setup, an action, a required state or pixel check, a test, or cleanup failed. No paired verdict is published. |

The baseline on BloodyWerk `4af9f426` matched all 21 checkpoints through Back (123 native events). The [recorded run](observed.md) repeated those checks and added two clicks using the same desktop, worker and terminal helper binaries. Both runs kept Chat beside Explorer and preserved Forward through the temporary picker. The native app has a separate workspace toolbar, terminal command field and browser tab list. Those visual differences are outside the state comparison.

### Check Forward after a pane focus change

After reload, select the first browser tab and use the window toolbar's Back button. Both renderers must keep the resized split throughout these steps.

| Action | Selected browser | Focused field | Enabled direction |
|---|---|---|---|
| Back | Second | Address | Forward |
| Click the Chat composer | Second | Message | Forward |
| Forward | First | Address | Back |

Back and Forward must each redraw both browser labels. In the recorded run, Forward changed 830 pixels across the two labels in Werk and 9,198 in BloodyWerk. This exercises [Werk's pane focus rule](https://github.com/n8n-io/werk/blob/81ba23b4a2e256d3b30e9b628ad0676ee753e8ae/apps/desktop/test/nav-history.test.ts#L48) through the rendered controls. To check the comparison logic alone, run `scripts/build-queue.sh blood --frozen test apps/desktop --engine native -k 'UI pair'` with the pinned compiler on your path.

## What runs

- Werk runs its unmodified [verify-werk CLI](https://github.com/n8n-io/werk/blob/81ba23b4a2e256d3b30e9b628ad0676ee753e8ae/.agents/skills/verify-werk/SKILL.md) in a hidden Electron development instance. Only that fixture uses the CLI’s renderer connection. The driver checks the fake endpoint and doctor results, uses the stock project and hello fixtures, and dismisses the delayed interview prompt. Its only direct setup call configures an idle shell.
- BloodyWerk starts the actual desktop with an offscreen snapshot and drives the same native event runner used by [the standalone check](../../docs/ui-evidence.md). The additional startup image has no Werk counterpart and is excluded. Each app gets a private FieldNotes repository, a read-only loopback reply and an idle non-login shell. No browser navigation or terminal input is sent.
- The launch profile denies access to user homes, mounted volumes, keychain services, external launch commands and non-loopback IP destinations. The stock verifier’s Electron flags run inside that profile. The optional WebKit companion needs a process query unavailable inside this sandbox. The native blank tabs use the built-in store.
- The two drivers use keyboard shortcuts, visible controls, tab context menus and a pointer drag. They compare Settings history, Explorer placement, input focus, tab ordering and selection. Both must draw terminal above Chat beside a full-height right pane. Browser cycling must redraw both tab labels. The horizontal divider must move exactly 48 logical pixels and stay there across renderer reload.
- The pinned Node runner executes `pane-layout`, `nav-history`, `app-keys`, `panel-shortcut` and `shortcut-catalog`. Only [pane-layout.test.ts line 52](https://github.com/n8n-io/werk/blob/81ba23b4a2e256d3b30e9b628ad0676ee753e8ae/apps/desktop/test/pane-layout.test.ts#L52) is paired with [the uncached Blood case](../../apps/desktop/pane_layout_tests.blood#L41). Those tests exercise automatic placement beside Chat. In the GUI, the user selects the existing browser before pressing Command+Shift+B. A reload keeps workers alive.

The [shared sequence](../../apps/desktop/ui_evidence_pair_data.blood) lists each key and pointer action. Browser numbers are positions from the left. The [stock Node test invocation](../../apps/desktop/ui_evidence_pair_cases.blood) needs the frozen workspace install, including `tsx`, `@n8n-werk/host/raw-loader` and Node 24's `--experimental-test-module-mocks` flag.

The images have different frame sizes and application chrome. The comparison uses each renderer’s control geometry and within-renderer pixel changes. Field focus comes from the Werk accessibility tree and the presented native control tree. This check cannot establish pixel identity, physical keyboard routing, external link handling, live browser content or browser identity after restart.

# Paired desktop observations on macOS arm64

Werk `81ba23b4a2e256d3b30e9b628ad0676ee753e8ae` and BloodyWerk `6122e0d898ba2c5744fca8b00c35e93153e74a6b`. Of 21 paired checkpoints, 0 differed. View or history differed at 0 and text-field focus at 0. These counts can overlap. The native driver delivered 123 input events. Its extra launch image is excluded.

The unmodified Node runner passed 66 tests in five files. Only one has a paired verdict here. `apps/desktop/test/pane-layout.test.ts:52` and `apps/desktop/pane_layout_tests.blood:41` both passed “a terminal above chat does not prevent reuse of the full-height browser on the right”. The native verdict was uncached. These unit tests exercise automatic placement. The GUI selects the right browser before opening a second blank tab.

History records the available directions from the visible toolbar controls on both sides. Focus names the visible workspace input that reported focus when captured. “none” includes focus on buttons or dividers. Settings inputs were excluded. A dash in the last column means the measured view, selection, history and input focus agreed. The check does not assert visual identity.

| Step | Werk | History | Focus | BloodyWerk | History | Focus | Differences |
|---|---|---|---|---|---|---|---|
| 01-chat | Chat | — | message | Chat | — | message | — |
| 02-settings | Settings | Back | n/a | Settings | Back | n/a | — |
| 03-back | Chat | Forward | none | Chat | Forward | none | — |
| 04-forward | Settings | Back | n/a | Settings | Back | n/a | — |
| 05-back | Chat | Forward | none | Chat | Forward | none | — |
| 06-files | Chat + Explorer | Forward | none | Chat + Explorer | Forward | none | — |
| 07-return | Chat | Forward | none | Chat | Forward | none | — |
| 08-picker | New tab picker | Forward | chooser | New tab picker | Forward | chooser | — |
| 09-chat | Chat in strip | Forward | message | Chat in strip | Forward | message | — |
| 10-picker | New tab picker | Forward | chooser | New tab picker | Forward | chooser | — |
| 11-terminal | Terminal | Back | shell | Terminal | Back | shell | — |
| 12-browser | Browser 1 | Back | address | Browser 1 | Back | address | — |
| 13-right | Terminal / Browser 1 | Back | address | Terminal / Browser 1 | Back | address | — |
| 14-up | Terminal over Chat / Browser 1 | Back | shell | Terminal over Chat / Browser 1 | Back | shell | — |
| 15-reuse | Terminal over Chat / Browser 2 of 2 | Back | address | Terminal over Chat / Browser 2 of 2 | Back | address | — |
| 16-previous | Terminal over Chat / Browser 1 of 2 | Back | address | Terminal over Chat / Browser 1 of 2 | Back | address | — |
| 17-next | Terminal over Chat / Browser 2 of 2 | Back | address | Terminal over Chat / Browser 2 of 2 | Back | address | — |
| 18-drag | Terminal over Chat / Browser 2 of 2 | Back | address | Terminal over Chat / Browser 2 of 2 | Back | address | — |
| 19-reload | Terminal over Chat / Browser 2 of 2 | — | address | Terminal over Chat / Browser 2 of 2 | — | address | — |
| 20-switch | Terminal over Chat / Browser 1 of 2 | Back | address | Terminal over Chat / Browser 1 of 2 | Back | address | — |
| 21-history | Terminal over Chat / Browser 2 of 2 | Forward | address | Terminal over Chat / Browser 2 of 2 | Forward | address | — |

## Divider geometry

Coordinates are logical pixels from the upper left. The vertical divider spans both left panes. The horizontal divider ends at the vertical divider.

| Step | Renderer | Frame | Vertical center x | Vertical extent | Horizontal center y | PNG SHA-256 |
|---|---|---|---:|---|---:|---|
| 15-reuse | Werk | 1280 × 820 | 789 | 40–812 | 426 | `da716d820f031376f8cf7f776fe37b6b6e49c8514e4d1f22724fd02b4b677e2d` |
| 15-reuse | BloodyWerk | 1248 × 788 | 770 | 79–780 | 429 | `5e64b4c8fa4d5e675bc9997f9c715328e4387edfd350279dbded8b2463449956` |
| 18-drag | Werk | 1280 × 820 | 789 | 40–812 | 474 | `48f69c828a5ec2de38e2cc05c2ac8e73467ddf4da07805eb7fbff93be59e4de6` |
| 18-drag | BloodyWerk | 1248 × 788 | 770 | 79–780 | 477 | `7b74ba9e6b9fa54af64c5a28b66bfb5e0c965bc16b9d2fc584a7b6fb2c0ea070` |
| 19-reload | Werk | 1280 × 820 | 789 | 40–812 | 474 | `d7f3d635928b9152a1c492eaf0d807e3e6e84dbcd66cc6385165536cd4c4a13e` |
| 19-reload | BloodyWerk | 1248 × 788 | 770 | 79–780 | 477 | `97733286af1fd3b417586fda4d1e75dba531b8b862281491afc680f670ad480a` |

Browsers stayed blank and the native app used its built-in tab store. The idle shells received no input. Both renderers ran offscreen. The reload kept each application's workers alive.

## Run identity

Node v24.22.3, Electron 44.5.1. SHA-256 hashes identify this run's files. Fresh fixtures can render different icons and caret states.

| File | SHA-256 |
|---|---|
| Desktop | `209c46c23109a5a7e60d0d4f1e7391f17cdf9bdfeea90e64cb065bdf88a6efab` |
| Worker | `220de42d218c08bfa17c89a4ca564893111be6887a805ef9f41ed50bd328d9fa` |
| Terminal helper | `2e6e09f985586d4b30ca9ff42b487137718b00fbbadfae878418f820b10e11a3` |
| Pair verifier | `a10fa736bcfd266adadf1513e4edd574e0ac89c488fea44b1bdab0a8bfed5605` |
| Node TAP | `66230bb3aa8f3f74ca4d21f7edfd424a280d8d1f7cf188d464badbe7845338ed` |
| Blood verdict | `ffae159c011be63284483575dcb3dcfeb67d91fa88d5885e0382af8560a2dac2` |

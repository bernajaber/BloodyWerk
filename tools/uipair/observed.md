# Paired desktop observations on macOS arm64

Werk `81ba23b4a2e256d3b30e9b628ad0676ee753e8ae` and BloodyWerk `f7feac698c1d1152a2b16f365c6784a549bf38fd`. Of 21 paired checkpoints, 14 differed. View or history differed at 7 and text-field focus at 9. These counts can overlap. The native driver delivered 123 input events. Its extra launch image is excluded.

The unmodified Node runner passed 66 tests in five files. Only one has a paired verdict here. `apps/desktop/test/pane-layout.test.ts:52` and `apps/desktop/pane_layout_tests.blood:41` both passed “a terminal above chat does not prevent reuse of the full-height browser on the right”. The native verdict was uncached. These unit tests exercise automatic placement. The GUI selects the right browser before opening a second blank tab.

History records the available directions from Werk’s toolbar and the native navigation stacks. Focus names the visible workspace input that reported focus when captured. “none” includes focus on buttons or dividers. Settings inputs were excluded. A dash in the last column means the measured view, selection, history and input focus agreed. The check does not assert visual identity.

| Step | Werk | History | Focus | BloodyWerk | History | Focus | Differences |
|---|---|---|---|---|---|---|---|
| 01-chat | Chat | — | message | Chat | — | message | — |
| 02-settings | Settings | Back | n/a | Settings | Back | n/a | — |
| 03-back | Chat | Forward | none | Chat | Forward | message | field focus |
| 04-forward | Settings | Back | n/a | Settings | Back | n/a | — |
| 05-back | Chat | Forward | none | Chat | Forward | message | field focus |
| 06-files | Chat + Explorer | Forward | none | Explorer | Back | none | Explorer placement, history |
| 07-return | Chat | Forward | none | Chat | Back | message | history, field focus |
| 08-picker | New tab picker | Forward | chooser | New tab picker | Back | chooser | history |
| 09-chat | Chat in strip | Forward | message | Chat in strip | Back | message | history |
| 10-picker | New tab picker | Forward | chooser | New tab picker | Back | chooser | history |
| 11-terminal | Terminal | Back | shell | Terminal | Back | none | field focus |
| 12-browser | Browser 1 | Back | address | Browser 1 | Back | none | field focus |
| 13-right | Terminal / Browser 1 | Back | address | Terminal / Browser 1 | Back | address | — |
| 14-up | Terminal over Chat / Browser 1 | Back | shell | Terminal over Chat / Browser 1 | Back | shell | — |
| 15-reuse | Terminal over Chat / Browser 2 of 2 | Back | address | Terminal over Chat / Browser 2 of 2 | Back | none | field focus |
| 16-previous | Terminal over Chat / Browser 1 of 2 | Back | address | Terminal over Chat / Browser 1 of 2 | Back | address | — |
| 17-next | Terminal over Chat / Browser 2 of 2 | Back | address | Terminal over Chat / Browser 2 of 2 | Back | address | — |
| 18-drag | Terminal over Chat / Browser 2 of 2 | Back | address | Terminal over Chat / Browser 2 of 2 | Back | none | field focus |
| 19-reload | Terminal over Chat / Browser 2 of 2 | — | address | Terminal over Chat / Browser 2 of 2 | — | none | field focus |
| 20-switch | Terminal over Chat / Browser 1 of 2 | Back | address | Terminal over Chat / Browser 1 of 2 | — | address | history |
| 21-history | Terminal over Chat / Browser 2 of 2 | Forward | address | Terminal over Chat / Browser 1 of 2 | — | none | selected tab, history, field focus |

## Divider geometry

Coordinates are logical pixels from the upper left. The vertical divider spans both left panes. The horizontal divider ends at the vertical divider.

| Step | Renderer | Frame | Vertical center x | Vertical extent | Horizontal center y | PNG SHA-256 |
|---|---|---|---:|---|---:|---|
| 15-reuse | Werk | 1280 × 820 | 789 | 40–812 | 426 | `7d19f21dc234a26413e23e64816356c853e8c34c83c954c72104f54b2be21a07` |
| 15-reuse | BloodyWerk | 1248 × 788 | 770 | 79–780 | 429 | `0cae58620466c65e724c22f87c211dab708edb5ebb1cea8f3e79db220fe52145` |
| 18-drag | Werk | 1280 × 820 | 789 | 40–812 | 474 | `867342f004bf834b9b13b1210c11596adfbbf3e25da1e1efa646dc9183b6ef05` |
| 18-drag | BloodyWerk | 1248 × 788 | 770 | 79–780 | 477 | `9b42f294422673882b06d54568fd01590c754099f4a70ab8694df9a9ad6099cb` |
| 19-reload | Werk | 1280 × 820 | 789 | 40–812 | 474 | `9103787b19b40537ac7bb6be0c67dc9225cb3adf2daad2c1172d60bfe4f599a5` |
| 19-reload | BloodyWerk | 1248 × 788 | 770 | 79–780 | 477 | `09f1e159f8df4829859d526a3414d6d5862760bec08e4e8ac00b3e9bf1963876` |

Browsers stayed blank and the native app used its built-in tab store. The idle shells received no input. Both renderers ran offscreen. The reload kept each application's workers alive.

## Run identity

Node v24.22.3, Electron 44.5.1. SHA-256 hashes identify this run's files. Fresh fixtures can render different icons and caret states.

| File | SHA-256 |
|---|---|
| Desktop | `3c634ee3b087c42b2f73f0239cbcec95f52655a523257b6cd0140cc1f2a22dbc` |
| Worker | `70786a59f85ec7d8367a3b4b0912c7984ac5fcccf41f02ca2efb8decd6d2ece3` |
| Terminal helper | `2e6e09f985586d4b30ca9ff42b487137718b00fbbadfae878418f820b10e11a3` |
| Pair verifier | `cd03cf4c6e63d570e61ed1954d45575ecced307eb8a9edaad93f0168a4d9e0a1` |
| Node TAP | `01b66de385cf451f3269f9c925ff2cdfc235203c990730e3d1752f3f0886f307` |
| Blood verdict | `2860e4c44fad08f7e95bb75268c1d47ecc3fcb3285eedf1ab2cc36b48dcf69c6` |

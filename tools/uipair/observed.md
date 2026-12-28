# Paired desktop observations on macOS arm64

Werk `81ba23b4a2e256d3b30e9b628ad0676ee753e8ae` and BloodyWerk `f9e0daf7ff50e0d5ca2536a32859520028c7ee35`. Of 23 paired checkpoints, 0 differed. View or history differed at 0 and text-field focus at 0. These counts can overlap. The native driver delivered 129 input events. Its extra launch image is excluded.

The unmodified Node runner passed 66 tests in five files. Only one has a paired verdict here. `apps/desktop/test/pane-layout.test.ts:52` and `apps/desktop/pane_layout_tests.blood:41` both passed “a terminal above chat does not prevent reuse of the full-height browser on the right”. The native verdict was uncached. These unit tests exercise automatic placement. The GUI selects the right browser before opening a second blank tab.

History records the enabled Back and Forward controls in each app’s toolbar. Focus names the visible workspace input that reported focus when captured. “none” includes focus on buttons or dividers. Settings inputs were excluded. A dash in the last column means the measured view, selection, history and input focus agreed. The check does not assert visual identity.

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
| 22-compose | Terminal over Chat / Browser 2 of 2 | Forward | message | Terminal over Chat / Browser 2 of 2 | Forward | message | — |
| 23-forward | Terminal over Chat / Browser 1 of 2 | Back | address | Terminal over Chat / Browser 1 of 2 | Back | address | — |

## Divider geometry

Coordinates are logical pixels from the upper left. The vertical divider spans both left panes. The horizontal divider ends at the vertical divider.

| Step | Renderer | Frame | Vertical center x | Vertical extent | Horizontal center y | PNG SHA-256 |
|---|---|---|---:|---|---:|---|
| 15-reuse | Werk | 1280 × 820 | 789 | 40–812 | 426 | `299cafa3d1122c9d5ec20faeb9a317fbc5a0c7c547a0ef607c46fa566706985b` |
| 15-reuse | BloodyWerk | 1248 × 788 | 775 | 79–780 | 429 | `5f657843f09ca9ba48eff92046e4e8dcbb3cf5482bf1b3db6a94c59f3ab05514` |
| 18-drag | Werk | 1280 × 820 | 789 | 40–812 | 474 | `1ef48d0324e78c06a33b765e23f8c4abed7b3215f6a1843f678ba28d8ec92bf3` |
| 18-drag | BloodyWerk | 1248 × 788 | 775 | 79–780 | 477 | `0d581b30ecef82556fb5514f863ad168ce1b3c71ed14103e90d8f9f35a2d4dc6` |
| 19-reload | Werk | 1280 × 820 | 789 | 40–812 | 474 | `08d837f17c094260d125fc5f716cc3f32d69062217a42101e0fb787e4668581a` |
| 19-reload | BloodyWerk | 1248 × 788 | 775 | 79–780 | 477 | `286c95bf557c98ae3d759a7aedff1ce470b66aecd43483e51affe392b55eddbc` |

Browsers stayed blank and the native app used its built-in tab store. The idle shells received no input. Both renderers ran offscreen. The reload kept each application's workers alive.

## Run identity

Node v24.22.3, Electron 44.5.1. SHA-256 hashes identify this run's files. Fresh fixtures can render different icons and caret states.

| File | SHA-256 |
|---|---|
| Desktop | `d3081e5498ead0b2e9ef24347cc2c8fad52239cf24ca4cb26e2705b0396fcb84` |
| Worker | `baf7993f91307eb2045573499d467a45bdfdb450eb27ad758d19328c548f692a` |
| Terminal helper | `beb368673a990b5b988a61ce552c8cf54ffaac3ad258724ad96659ebf52eddce` |
| Pair verifier | `17243e0a6abb41e18686c065f90a7bcc4f3b52485f29590827f5f600c0f35a1b` |
| Node TAP | `66bdd826182ae366bc006736f15773e081c4c3a67aaad9a7420478dabd7e603d` |
| Blood verdict | `e5219b795daaf443535d9d0b2ab722db60f210349aa9964e4f6223ca88e62893` |

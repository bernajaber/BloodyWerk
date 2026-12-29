# Web: discussões de código salvas na revisão

Real app, real server, synthetic data, throwaway profiles. Compared main `d0f11c4a`, imported commit `10cb10c4` and final `4be30583`.

**Limit:** in Chrome 159 the forms tested get 403, on main too, because `Referrer-Policy: no-referrer` makes Chrome send `Origin: null`. For these captures the test browser changed that one response header to `same-origin`. The app was not changed. The fix goes in a separate card. Until it lands, this feature cannot be used in Chrome. See `chrome-origin-403.txt`.

| Check | Result |
| --- | --- |
| main | Counts only, points to the desktop (`01-main-review.png`) |
| Open without confirming | No request sent (`04-final-ask.png`) |
| Own file name in a comment | Shown in `10cb10c4`, withheld in final (`02`, `06`) |
| Own path in a follow-up | Shown in `10cb10c4`, withheld in final (`03`, `05`) |
| Save a comment | 303, stored by the host (`07`, `host-state-after.json`) |
| Save from an outdated tab | 409, text not stored (`08`) |
| Dismiss, then reopen a finding | 303 and 303 (`09`, `10`) |
| apps/web tests with both executables | 113 passed, 0 failed (`test-after-fix.txt`) |
| New test before the fix | Failed as expected (`test-before-fix.txt`) |
| Check, lint, web build, CI shards | Passed |

Other files named in the text still appear, as the README says. Names under 4 characters are not withheld, and the README does not say so. No video: the browser tool has no ffmpeg.

Test command, after `./scripts/bootstrap.sh` and `./scripts/build.sh server` and `web`:

```sh
export PATH="$PWD/.local/toolchain:$PATH" BLOOD_NO_VERDICT_CACHE=1
BLOODYWERK_SERVER_TEST_BIN="$PWD/build/bin/bloodywerk-server" BLOODYWERK_WEB_TEST_BIN="$PWD/build/bin/bloodywerk-web" \
  ./scripts/build-queue.sh ./scripts/test-native.sh apps/web --engine native --timeout 150
```

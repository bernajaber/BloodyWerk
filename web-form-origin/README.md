# Web forms refused in Chrome (403)

Before: main d0f11c4a. After: the apps/web fix, committed as 3dd9fc43 on top of that base. Captured before the commit, from the same source. Real app, Chrome 159.0.8154.113, disposable profiles, no request headers altered.

| Form | Before | After |
| --- | --- | --- |
| Sign in | 403, Origin: null | 303, exact origin |
| Appearance | 403, Origin: null | 303, exact origin, dark theme applied |
| Sign out | 403, Origin: null | 303, exact origin |

## Screenshots
- Sign in: before-02-signin-403.png, after-01-signed-in.png
- Appearance: before-04-appearance-403.png, after-02-appearance-dark.png
- Sign out: after-03-signed-out.png (before is transcript only)

## Security checks after the fix
- Raw POST /signin: Origin null 403, other loopback origin 403, exact origin 303.
- External link and synthetic Google gateway received no referrer.
- /callback still sends no-referrer.

## Checks (after-checks.txt)
- check ok, lint 0 findings, git diff --check clean.
- apps/web: 111 executed, 111 passed, 0 skipped.
- On main, a temporary policy test failed: "no-referrer" != "same-origin" (before-test.log).

## Reproduce
Build with `BLOODYWERK_BUILD_MODE=--dev ./scripts/build.sh web` and the same for `server`. The exact scripts are repro-before.js.txt and repro-after.js.txt, run in n8n Werk run_script with Playwright. They expect harness/ at build/proof-harness.

## Limits
- Before-state appearance and sign out used a session created over raw HTTP, with its cookie added to Chrome, because sign in was blocked.
- Google was synthetic and cancelled before "Open workspace"; automated tests cover that step.
- No real Google account, other browsers or full CI run.

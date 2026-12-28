# Host browser tools

The pinned Werk suite exercises an injected browser control. A thread owner creates a `host.BrowserSession` with a private scratch directory. When a control is assigned, `host.browser_tools()` supplies function specs, catalog rows for `find_tools` and the Browser prompt section. Both direct requests and `call_tool` use the same session. `host.browser_approval` validates a request before review. `host.browser_tool` checks policy and bot access again before dispatch.

A control supplies document metadata, text, interactive element descriptors in document order, evaluation results, frames and PNG bytes. It owns navigation policy, the current document, element validity and cancellation of in-flight requests. The script interpreter accepts a bounded subset of page calls, local bindings, conditions and returned JSON through ScriptKit's syntax tree. It forwards evaluation payloads to the assigned control. It has no general-purpose host, command or filesystem bindings. The parser limits source to 65,536 bytes and 8,192 tokens. A run has 60 seconds and at most 300 page calls.

The shipped passive web panel has no agent DOM control. Ordinary desktop turns therefore do not advertise these tools. The fake-control tests establish host request and response behavior only. They give no renderer, live-site, authentication or screenshot-fidelity coverage.

## Reproduce

Use a disposable home and temporary directory. Run the native tests with the pinned toolchain on PATH.

~~~sh
BLOOD_NO_VERDICT_CACHE=1 scripts/build-queue.sh blood --frozen test packages/host --engine native -k 'Werk browser ' -k 'Browser control ' -k 'Bot browser '
~~~

The regular paired runner reads [the 13 mappings](../parity/pairs/host-browser.tsv) and [the reviewed source blob](../parity/reference.tsv). Run `scripts/parity.sh` from a clean checkout for the combined report. The original file at `packages/host/test/browser-tools.test.ts` uses the built-in Node test runner, tsx and Werk's raw module loader. Install the pinned dependencies with lifecycle scripts disabled. The fixture uses an in-memory control, synthetic document objects, timers, an eight-byte PNG signature and a private temporary directory. Its URL strings are inert. It needs neither an installed browser nor a network service.

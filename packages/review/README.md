# Review, guides and canvas

This Blood package implements Werk's review state, local diff analysis, code walkthroughs, pages, diagrams and interactive cards. The RPC surface uses `review.methods()` and `review.call(name, args, root, cwd)`. Pass a JSON array as `args`, the absolute application state directory as `root`, and the resolved project checkout as `cwd`. A result is `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}`. Unknown methods return `Unknown method`.

The host owns authorization, thread membership and checkout selection. It provides `std.sys.Fs`, `std.sys.Env`, `std.sys.Clock`, `std.sys.Process`, `std.sys.Random` and `std.os.Libc`. Standard-library file locks and descriptor-relative file access require `ffi: Ffi {}`. There is no custom native code. Dependencies are `bw`, `gitops` and `protocol`.

## Public methods

Only the following upstream invokes are advertised. The host resolves these channel names to the method names in the first column. `scope` is optional and has the form `{"stage":"branch","base":"main","head":"<full commit id>"}`. Omitting `head` uses the current branch comparison.

| Method | IPC channel | Arguments | Result |
| --- | --- | --- | --- |
| `getReview` | `review:get` | `[threadId]` | Saved `ReviewState` with old defaults, or an empty review |
| `saveReview` | `review:save` | `[threadId, state]` | `null` after merging client decisions with host findings and run state |
| `generateReviewGuide` | `review:guide` | `[threadId, paths, fingerprint, scope?]` | Saved `ReviewGuide` in reading order |
| `startAgentReview` | `review:agent-start` | `[threadId, paths, fingerprint, scope?]` | Completed local run or pending model review. Poll `getReview` for status, findings and summary |
| `stopAgentReview` | `review:agent-stop` | `[threadId]` | `null`. Closes the current run and preserves partial findings |
| `askReview` | `review:ask` | `[threadId, question]` | Answer as a string. The client saves questions and follow-ups |
| `getCodeGuide` | `thread:code-guide` | `[threadId, callId]` | Saved `CodeGuideSnapshot`, including captured source text |

The direct review methods use deterministic local checks. They flag possible conflict markers, explicit breakpoints and trailing whitespace on added lines. A local answer quotes the selected code or reports changed regions with declarations and line counts. It makes no claims about the author's intent. Reading guides group implementation, build files, tests, documentation and files without a text diff. The host can send these operations to an explicitly selected review model.

## Enable model reviews

Set `BLOODYWERK_REVIEW_MODEL` on the host process to the exact ID of a model saved in Settings or a `provider/model` spec. The model uses the [provider settings](../models/README.md) for that connection. An unset or empty value keeps all three operations local, even when the thread has a chat model, Settings has a default, or `WERK_MODEL` is set. An invalid explicit choice fails the request. Neither a review RPC nor a thread setting can supply a provider key or redirect the request.

For example, with an existing local thread, a checkout containing `src/total.blood` and an Ollama server running the chosen model, replace `thread-id` with the actual thread ID.

```sh
export BLOODYWERK_REVIEW_MODEL=ollama/llama3.2
build/bin/werk rpc generateReviewGuide '["thread-id",["src/total.blood"],"change-1"]'
build/bin/werk rpc askReview '["thread-id",{"path":"src/total.blood","question":"Why did the total change?"}]'
build/bin/werk rpc startAgentReview '["thread-id",["src/total.blood"],"change-1"]'
build/bin/werk rpc getReview '["thread-id"]'
build/bin/werk rpc stopAgentReview '["thread-id"]'
```

The provider receives selected diffs, recent user and assistant text, and the review question or guide context. Branch comparisons can include up to 20 local commit subjects. Reviewers do not run commands or tests, fetch pull request metadata, send raw tool output or open attachments. Check the selected files and transcript for sensitive data before opting in. The same explicit model handles guides, questions and findings.

Guides and questions wait for a response. A model-backed agent review requires an idle local thread and immediately returns a `running` record after preparing the comparison and starting the worker. Poll `getReview` for `agentReview.status`, `agentReview.activity` and `findings`. The worker commits validated findings and summary together. `stopAgentReview` closes the run as `stopped` and interrupts the provider request. A replacement also cancels the previous run. If a worker dies, `getReview` settles its run as interrupted after a 15-second startup grace period.

The worker receives the snapshot over a private pipe with a 12 MiB limit for the prepared review and a 16 MiB limit for the complete envelope. A one-use digest in the existing review metadata binds the snapshot, thread, checkout and selected connection. The worker resolves credentials locally. Changed provider destinations, replaced reviews and replayed requests are rejected. No extra copy of the prompt is saved on disk. The provider timeout is 120 seconds for questions, 180 for guides and 300 for background reviews. Each model call is recorded against the parent thread and project in the [usage ledger](../ledger/README.md). Guides and questions use `review-guide` and agent reviews use `agent`.

## Local change review

These additional names are callable through `review.call` for the embedding host. They are absent from `review.methods()`. Use the local wrapper only for the operations the client should be allowed to reach.

| Call | Behavior |
| --- | --- |
| `collectReviewChanges [threadId, paths?, scope?, context?]` | Returns the comparison fingerprint, ordered paths, guide and finding staleness, totals, and per-file hunks with old and new positions, code, context, nearest declaration, anchor and truncation flags |
| `reviewGuideSteps [threadId, currentPaths]` | Keeps the saved order, drops gone files and appends new paths exactly once |
| `reviewAnnotations [threadId, path, diff, scope?]` | Resolves comments as `exact`, `moved`, `outdated`, `other-comparison` or `unresolved` when the relocation budget is exhausted |
| `editReviewComment [threadId, operation, diff?]` | Applies one edit under the thread lock and returns the saved state |
| `reviewQuoteRanges [threadId, itemId, textNodes]` | Returns UTF-16 ranges and start/end node offsets for saved quotes on a rendered transcript item. Pass text node strings in DOM order |
| `formatReviewMessage [threadId, note?, includeQuotes?]` | Returns a composer draft with fenced code and optionally interleaved transcript quotes |

`gitops` owns all checkout operations. The only calls used are `getFileDiffs`, `getStagedChanges`, `getUnstagedChanges` and `getBranchLog`. Without explicit paths, project collection combines staged and unstaged paths in first-seen order, or uses the requested branch's files. An existing comparison can be passed as `context.diffs`, with one `{original, modified, additions?, deletions?, binary?, othersExcluded?}` or `{error}` per path. To collect paths from supplied data, pass `[]` for paths, `null` for no branch, and both `staged` and `unstaged` arrays of `{path}` in the context. Supplied diffs never trigger a checkout read.

Comment operations use `op`. For `add` pass `path`, `side` (`old` or `new`), one-based inclusive `startLine` and `endLine`, `text` and optionally `stage` (`staged` or `unstaged`) or `scope`. Pass the file diff as the third argument. `edit` takes `id` and `text`. `delete` and `fromAsk` take an `id`. `decide` takes a finding `id`, `decision` (`added`, `dismissed` or `undo`) and optionally `fingerprint` and `scope`. Adding a finding needs the current file diff. The recorded branch and commit carry over to the new comment. An old-side anchor of zero means before the first current line. Relocation never changes saved evidence.

A diff batch is bounded to 64 MiB, 10,000 paths, 16 MiB and 250,000 lines per side. The changed middle is aligned with a longest common subsequence up to four million line pairs. Larger rewrites use a removal followed by an insertion. Context annotations have a shared 2 MiB target and a 200-hunk limit per file. Prompt diffs use 16,000 UTF-16 units per file and 120,000 overall. Unavailable and binary files are identified explicitly.

## Trusted model handoff

Keep these callbacks out of unrestricted client dispatch. The host owns provider selection, credentials, cancellation and recovery. This package has no model transport and sends no user data.

1. Call `prepareReviewModel [method, originalArgs, context?]` where `method` is `generateReviewGuide`, `askReview` or `startAgentReview`. `context` accepts optional `conversation` and `branch` text, ordered `diffs`, and `paths` for a whole-change question with no saved guide.
2. Retain the successful value as `request` in the host. It contains read-only `messages`, empty `tools`, `timeoutMs`, and `responseFormat` for JSON tasks. Pass only the model inputs to an authorized provider. A prepared agent review also saves a pending `request.run` which the host can return to its client.
3. Call `completeReviewModel [request, assistantText]` using the original trusted request. Guide and finding output may also be parsed JSON. The guide expects `{steps:[{title,why,supporting,files:[{path,note}]}]}`. Unreviewed paths and duplicates are dropped and real omitted paths are appended. The review expects `{summary,findings:[{path,startLine,endLine,severity,title,comment,suggestion?}]}`. Severity is `must`, `should`, `nit` or `good`. Every finding must name a reviewed text file with current lines. Ranges are clamped and client decisions and IDs are assigned locally. An answer is plain text. The result is a saved guide, finished run or trimmed answer.
4. For streaming, use `reviewRunEvent [threadId, reviewThreadId, event]`. Events are `{"type":"activity","text":"..."}`, `{"type":"finding","finding":{...}}`, or `{"type":"finish","status":"completed","summary":"..."}`. Submit each finding once, then finish without resending it. Use `failed` with a sanitized `error` on provider failure, `cancelled` on cancellation, `interrupted` when recovering an abandoned run, and `step-limit` or `context-full` for those stopping conditions. Stop external work in the host when `stopAgentReview` is requested. Late and superseded run completions are rejected.
5. For a detached worker, reserve and claim one request with `reviewWorker [threadId, reviewThreadId, action, digest]`. The action is `reserve` or `claim`. Both require the same active run and the same 64-character lowercase hexadecimal digest. This callback is private to the host.
6. Use `reviewWithContext [method, originalArgs, context?]` to run the local implementation on the same evidence. It never invokes a provider.

```json
["askReview",["t",{"question":"Which statement changed?","path":"a.ts","side":"new","startLine":1,"endLine":1}],{"diffs":[{"original":"let x = 0;","modified":"let x = 1;"}]}]
```

## Code guides, pages and diagrams

The host can call `show_code_guide`, `show_page` and `show_view` or their camelCase aliases `showCodeGuide`, `showPage` and `showView` with `[threadId, callId, input]`. A successful capture returns immutable artifact metadata. Reuse its `group` and supply a new call ID to publish another version. The turn runner owns the corresponding `tool.started` and `tool.finished` events so `files.listProjectArtifacts` can group successful calls.

| Call | Behavior |
| --- | --- |
| `show_code_guide` | Accepts `{title,group?,question?,summary?,references:[{path,title,startLine,endLine,comment,diagram?}]}`. Captures each complete UTF-8 source file once, including uncommitted content |
| `navigateCodeGuide [threadId, callId, target?]` | Returns the current reference, full saved file, excerpt with two lines of context, previous and next indices, and the saved diagram filename when present |
| `renderGuideDiagram [threadId, title, diagram, step?]` | Returns static HTML containing escaped, generated SVG. Step zero shows the full graph and steps one onward highlight a stop |
| `showReviewDiagram [threadId, callId, {title,diagram,step?,theme?,group?}]` | Publishes the same drawing as an inline page |
| `show_page` | Accepts `{title,group?,html,theme?}` or `{title,group?,dir,pages?}`. The default reader reports `preview.inspected` as false |
| `getReviewPreview [threadId, callId, file?]` | Reads `index.html` by default. Returns HTML with sandbox and content policy metadata, or Base64 for other assets |
| `listReviewPreviewFiles [threadId, callId]` | Returns the immutable file manifest with media types, digests and byte lengths |
| `listReviewVersions [threadId, group?]` | Returns the thread's artifact metadata newest first |

Navigation accepts a zero-based index, `{action:"jump",index}`, `{action:"scroll",tops,readingLine}` or `{action}` with `current`, `next`, `previous`, `first` or `last`. The cursor persists per call. A guide supports up to 30 references, 200 lines per reference, 1 MiB per file and 5 MiB in total. Source paths may be checkout-relative, prefixed by the checkout basename, or absolute under the supplied checkout. There is one local mount. Directory traversal and symlinks are refused. A missing or corrupt guide never falls back to live source.

Diagrams accept Werk's `GuideDiagram` shapes. A `diagram` has unique `nodes`, optional `edges`, `groups`, `steps` and `direction` (`lr` or `tb`). A `sequence` has unique `actors` and ordered `messages`. Node paths are emitted as `data-path` for a host to open. Named themes are `n8n`, `linear`, `github`, `stripe` and `vercel`. A custom theme needs a hex `primary` and may include `surface`, `ink`, `muted`, `hairline`, `danger`, `onPrimary`, `radius`, `font` and a `dark` color set. A successful explicit choice persists by checkout. `project` restores detection from local stylesheets. Detection only considers safe hexadecimal root and Tailwind theme properties, simple variable aliases and radii. It ignores theme-switching scripts, imports, dependencies and symlinks.

Inline HTML has a 200,000-unit limit. Source checks flag app mockups and hold a group once for raw colors. A prototype must already be built under `.n8n-werk/pages/<threadId>/` or the existing legacy `.n8n-loop/pages/<threadId>/`. It may contain at most 5,000 files and 50 MiB. `pages` is one to six `{file,label,width?}` entries, with widths of 160–1,600 CSS pixels. The default is `index.html`. Source links and nonregular entries are skipped. The ordinary reader performs source checks and preserves the built files as bytes. It never builds, executes or uploads the page.

Inline HTML is wrapped in Werk's own design kit: the mode script, `kit.css`, the theme and `kit.js`, in that order. The document runs scripts, so treat it as untrusted. Show it live only through `files.readPreview`, whose headers put it on an opaque origin without a network. A host that shows the HTML of `getReviewPreview` instead must apply the returned `sandbox` and `contentSecurityPolicy`, which allow no script. The diagrams drawn natively (`showReviewDiagram` and `renderGuideDiagram`) are finished SVG in a document whose own policy blocks scripts. The saved page of a guide step is a kit page that draws its diagram with `canvas.diagram` or `canvas.sequence`, as in Werk, and has the same rules as any inline page.

The host calls `review.page_context` when a saved local turn can write pages. It creates a self-ignoring pages folder, migrates legacy preview directories when the destination is absent and provides the thread’s relative build path. Read-only and unattended prompts skip this setup.

A trusted embedder can provide a `PageInspector` to `review.inspected_page`. The inspector receives the intended URL, viewport width, exact document and the check script to run in the drawn page, all before publication. For a built page, it also receives the captured files. A report can supply errors, layout issues and rendered text. The message to the agent gives them in the words of Werk. `stopped` is read before and after each check and again before publication. A stopped call publishes nothing and records no attempt. An inline script error always blocks publication. Other reported problems hold the first attempt for a group and accompany a subsequent accepted attempt. The ordinary desktop uses static previews and runs no check script.

## Interactive cards and comments

`show_view` accepts `ShowViewInput`. The shared protocol validates all 21 components and icons. The local layer normalizes props, validates press actions, rejects cycles and limits each card to 512 KiB, 512 named elements, 32 levels, 2,048 expanded appearances and 256 named fields. Field names are unique per card.

`getReviewView [threadId, callId]` and `interactReviewView [threadId, callId, event]` return `{input,state,visible,layout,actions}`. The layout identifies the active body, card bands, trailing buttons and header tabs. Events address a visible element by `key`.

| Event | Effect |
| --- | --- |
| `{type:"tab",key,index}` | Select a zero-based tab |
| `{type:"toggle",key}` | Open or close a row's details |
| `{type:"pick",key,value}` | Select a single option or toggle a multiple-choice value |
| `{type:"input",key,name,value}` | Update a declared form field |
| `{type:"press",key}` | Return action descriptors for a row or button |

The host decides whether to apply each descriptor. A `reply` substitutes `{name}` once, joins array values with a comma and space, and trims to 2,000 UTF-16 units. An `open` action allows HTTP(S) without credentials or a Werk or legacy Loop thread link. A mod `rpc` contains the method, optional payload and current values. Never dispatch these against arbitrary host RPCs. No action is executed here. The client owns rendering, event collection and explicit user consent.

| Call | Result |
| --- | --- |
| `pickReviewPin [threadId, click]` | `comment-pick` with an element anchor or free point. Supply `clientX`, `clientY` and optional `scrollX`, `scrollY`, `altKey` and `element` |
| `placeReviewPins [threadId, viewport, pins]` | `comment-places` with viewport coordinates, `found` and optional `hidden`. Supply viewport scroll offsets, measured `elements`, and pins with `id` and `anchor` |
| `formatPageComments [threadId, callId, file, threads]` | A draft `{text,ids}` containing only the selected page's unsent user comments. Mark them sent through `files.editComments` after successful delivery |

The client supplies measured boxes as `{selector,tag,text?,alt?,ariaLabel?,left,top,width,height,hidden?}`. Selection uses the element's fractional offsets. Placement checks its selector and text prefix, then the first matching tag and prefix. The offsets for a free point are document coordinates. `files` owns page comment persistence. `workspace` owns the application's `getViewState` and `setViewState`.

## Storage and upstream mapping

Review state, run bounds, card controls, navigation, the artifact catalog and immutable records live below `<root>/review/<sha256(threadId)>/`. Project preferences live under `<root>/review/themes/`. The shared preview format is `<root>/threads/<threadId>/previews/<previewKey>/manifest.json` and `<root>/preview-assets/<sha256>.gz`. The host can use `protocol.preview_url` and `files.readPreview` with a registered thread. Original Werk code guides at `<root>/threads/<threadId>/code-guides/<previewKey>.json` are readable without importing the checkout. State writes use file locks and `bw.save`. Binary assets and create-once manifests use descriptor-relative temporary files and atomic links. Stored bytes are checked against their digest on read. The host owns retention and cleanup.

| Werk source | Blood implementation |
| --- | --- |
| `host/src/threads/review.ts` and `agent-review.ts` | `state`, `diff`, `changes`, `project`, `order`, `local` and `runs` |
| `core` guide, question and review prompts | `prompts`, trusted model callbacks and [host review execution](../host/review_model.blood) |
| `protocol/src/host-api/review.ts` and renderer selections | `state`, `comments`, `highlights`, `messages` and `identity` |
| `host/src/canvas/code-guide.ts` and protocol `code-guide.ts` | `walkthrough`, `diagram`, `layout` and `draw` |
| `host/src/canvas/page.ts`, preview files and design kit | `pages`, `prototypes`, `artifacts`, `preview_store`, `canvas_kit`, `kit_css`, `kit_js`, `check_scripts`, `documents`, `theme`, `project_theme` and `source_check` |
| `host/src/canvas/view-tools.ts`, protocol views and comment bridge | `views`, `controls` and `pins` with shared `protocol` validation and formatting |

## Verification

Run from the workspace root using Blood 0.0.25. Review package tests use supplied checkout responses. The host suite exercises real local files and loopback HTTP with synthetic credentials. Point `BLOODYWERK_TEST_BIN` at a freshly built CLI to also verify the detached worker, a Unicode diff larger than 256 KiB and cancellation across processes.

```sh
blood --frozen check
blood --frozen lint packages/review
BLOOD_NO_VERDICT_CACHE=1 blood --frozen test packages/review --timeout 60
BLOOD_NO_VERDICT_CACHE=1 BLOODYWERK_TEST_BIN="$PWD/build/bin/werk" \
  blood --frozen test packages/host -k 'Review model' --timeout 60
```

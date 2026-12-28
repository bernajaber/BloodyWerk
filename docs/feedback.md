# Feedback and interview requests

Native host delivery is **off by default**. Opening a diagnostic preview never sends a request. The host only posts in response to a validated `submitFeedback` or `requestInterview` invocation with delivery explicitly enabled. The local telemetry preference has no effect on these requests.

## Signing up for an interview

When the host has enabled feedback, open **Settings → System → Diagnostics** to review the interview invitation. Each window offers one invitation in Diagnostics. Closing it or choosing **No thanks** leaves a separate sign-up button available. Smoke runs and snapshots never show a form.

Only **Send name and email** queues a request. The host receives the trimmed name, email address and a new submission UUID. Retrying the same details keeps the UUID, and editing either field changes it. Closing the form clears the draft. A request already in progress can still finish. A late reply leaves any newer draft alone.

The last 16 anonymous form transitions stay in window memory. Their flow IDs are separate from the submitted UUID. These transitions contain no names, email addresses or diagnostics and are never saved or reported.

## Reviewing diagnostics

`previewFeedbackReport` accepts an empty argument list. The response contains the report and a local `reportId`. A feedback request needs a category of `bug`, `idea`, or `other` and a trimmed comment of 1–10,000 UTF-16 code units. A caller can supply a UUID as `submissionId` to correlate the receipt.

- Omit `includeReport` or set it to `false` to send the comment without diagnostics. The host ignores a review ID in that case.
- Set `includeReport` to `true` and provide the reviewed `reportId` to attach the exact snapshot. A missing, changed, evicted, or expired snapshot returns `report_expired` and nothing is sent.
- A request with `includeReport` set to `true` and no ID authorizes collection of a fresh snapshot. A client showing a preview should always send its ID.

The host uses saved settings metadata, cached observations for trusted MCP servers, and counts from the workspace. It reads no credentials from a vault and does no server discovery. The report lists up to 256 provider and 256 server entries. Only public provider and model labels are retained. The host counts saved models and the tools permitted by the last matching MCP discovery. Native builds identify the operating system and CPU, leave Electron unset and report the Node version as `n/a`.

For an eligible active local thread, the preview includes the total event count and up to 60 recognized operational events from the most recent 400 persisted rows. The preview omits prompts, replies, tool input and output, queue entries, names, paths and endpoints. It groups MCP tools under `mcp` and replaces free-form errors with a redaction marker. Only log level counts are included from the last 16 KiB of the profile startup log. The count of recognizable secrets is an estimate.

A private, atomically replaced file at `feedback-reviews/reviews.json` allows separate native RPC processes to share the last five reviews for one hour. Expiry is checked and stale records are pruned on access. With delivery disabled a new preview keeps only review metadata. With delivery enabled it also keeps the scrubbed report. Changing profiles or destinations requires a new preview. A read-only profile can still show a report, but a submission with an unavailable ID fails closed. Neither contact details nor comments nor webhook tokens are saved in this cache.

## Host configuration

Only trusted host environment variables select delivery destinations. A request cannot override the URL, token or attached files. Set `WERK_FEEDBACK_ENABLED` to exactly `true` or `1` to enable both workflows. With no URL overrides, explicitly enabled hosts use the pinned Werk feedback and interview webhooks. An empty URL disables its workflow.

| Variable | Purpose |
| --- | --- |
| `WERK_FEEDBACK_URL` | HTTPS endpoint for feedback |
| `WERK_FEEDBACK_TOKEN` | Optional feedback header token |
| `WERK_FEEDBACK_RECEIPT_URL_PREFIX` | Optional issue collection URL ending in `/` for a custom feedback endpoint |
| `WERK_INTERVIEW_URL` | Separate HTTPS endpoint for interview requests |
| `WERK_INTERVIEW_TOKEN` | Optional interview header token, independent of the feedback token |

Interview requests require a UUID, a name, and an email address. The interview body contains only those fields and the schema version. Feedback includes fixed application metadata and an optional diagnostic JSON attachment with its SHA-256 digest. The preview ID never appears in the attachment.

The transport uses system curl over HTTPS with no redirects, inherited proxies, or automatic retries. Its request configuration and payload go through standard input. A response is limited to 8 KiB. Treat `unknown` as an uncertain outcome and check before retrying. A `rejected` receipt can indicate local configuration, an expired review, or a rate limit. Only validated issue links are returned.

The standalone `ledger.call` API remains local. It stores review IDs and expiry times only and always rejects delivery.

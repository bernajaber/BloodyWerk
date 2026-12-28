# Using an authenticated managed checkout

Call `remote.checkout_call(root, selection, name, args)` from a trusted native host. The result is a normal Werk success or error envelope. Keep this call outside the generic renderer RPC table. The host must show the account, project and worktree and receive consent for the operation. A file name, conversation payload or provider response cannot select an account.

Build a `remote.CheckoutSelection` with the public `serverUrl` and `connectionTag` from the chosen account's current `accountStatus`, the selected `project_id` and the selected `worktree_id`. Use an empty string for the main checkout. For an editor or Git view opened from a conversation, supply its `thread_id` too. This stops a write if another device reclaims the conversation or holds a writer lease. Leave `thread_id` empty for a new conversation or an explicit claim. Neither a local directory nor a provider machine ID identifies a checkout. The native call locks account changes, verifies the stored login, checks the server capabilities and then sends the typed tuple to the selected origin.

| Action | Method and argument tuple |
| --- | --- |
| Start a guest conversation | `newThread` with `["p",null,"cloud"]` for project `p` |
| Move a known conversation to the selected checkout | `openThread` with `["thread-id"]` after the user confirms the change of placement |
| Read an ordinary file | `readFile` with `["demo/notes.txt"]` |
| Save a previous read | `saveFile` with `["demo/notes.txt","new text","text from the previous read"]` |
| Create a file | `saveFile` with `["demo/new.txt","new text",null]` |
| Paste a new image | `saveFileAsset` with `["demo/images/dot.png",base64]` using a canonical base64 string |
| Inspect status for a guest conversation | `getGitState` with `["thread-id"]` |

Thread replies contain the confirmed project, worktree, placement and thread ID. Read the conversation separately. The server verifies the thread's project and writer lease. File replies contain relative paths and inert data. The client validates inline raster bytes before returning an image. A conflicting save returns `saved:false` and the current text. Resolve the conflict before saving again.

For [other supported methods](../../apps/server/API.md#managed-checkout-files-and-git), use the same protocol tuples and keep any explicit place identical to the selection. Text edits use ordinary UTF-8 of at most 1 MiB. Image attachments accept up to 1 MiB of decoded PNG, JPEG, GIF or WebP bytes. Use the returned path because an existing name can cause a numbered suffix. The native client refuses private names, credential-like edits, arbitrary endpoints, local commands and unsupported methods. It never falls back to a local checkout. After a connection failure inspect the state before retrying a mutation. After a sign-in or server change obtain a fresh selection.

The offline tests use a disposable account directory, a memory vault and synthetic HTTP replies. They exercise consent, stale bindings, capability checks, failed responses and inert result validation. Run `blood --frozen test packages/remote/checkout_tests.blood --engine native` from the workspace root.

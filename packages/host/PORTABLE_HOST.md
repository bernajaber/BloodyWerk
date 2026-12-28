# Embed the file-backed host

An embedding shell can use the native RPC dispatcher and settings store without starting the desktop. The shell supplies `host.Services` and `host.HostLifecycle`, a trusted absolute data directory, and an absolute working directory. Call this API only for a trusted local client. Opening the host grants the same local capabilities as the ordinary native dispatcher.

~~~blood
let options = host.HostOptions { root: data_dir.clone(), cwd: project.clone() }
let server = host.boot_host(options)?
let client = protocol.RpcPeer.new()
if client.begin("getWorkspace") is .Ok(frame) {
    let result = client.receive(server.receive(frame))
    // Handle the .Reply event and its typed result here.
}
let drained = server.dispose(100)
~~~

Keep the host and its traffic on one event loop. Give the shell nonblocking `HostLifecycle` callbacks. Transfer responsibility for closing the shell's open storage to the host when calling `boot_host` or `boot_catalog_host`. A failed boot also closes storage. Set `feature_flags` to a JSON object of overrides to seed a new profile. Saved preferences win on later launches.

- With `start_mcp_after_ms` unset, the first successful `getSession` starts MCP. With a delay, `schedule_mcp` receives a ticket. Pass that ticket to `server.mcp_timer(ticket)` on expiry. `cancel_mcp` withdraws a pending start.
- `begin_mcp_close` initiates shutdown. The host polls `mcp_closed` until the deadline and then calls `close_storage` once, even if the worker is stuck. `dispose(timeout_ms)` returns whether the worker drained. A second call returns the same result.

## Opt in to model refresh

Use `host.boot_catalog_host(options, refresh)` in a shell that provides `host.HostCatalogJobs`. The ordinary host, CLI and desktop do not opt in automatically. Supply wall-clock Unix milliseconds from `now_ms`. Queue work from `submit` and deliver callbacks on the owning loop after `submit` returns. Keep blocking transport work on a separate worker.

| Job from the host | Shell action |
| --- | --- |
| `Every` | Set a recurring timer at `interval_ms`. Deliver its ticket to `server.catalog_timer(ticket)` on each tick. |
| `Download` | Run `models.download_registry()` on an approved worker. Return its optional string to `server.registry_ready(ticket, response)`. A forced job bypasses a fresh cache. The worker itself never writes the cache. |
| `Discover` | Supply already authorized picker metadata to `server.picker_ready(ticket, reply)`. Return `.Offline` on failure. |
| `SettingsChanged` | Deliver the serialized `settingsChanged` push to the client. It contains the public `getSettings` view. |
| `Cancel` | Cancel the specified timer or worker. The host rejects late completions and will not write their results. |

At startup, a validated cache younger than six hours avoids a download. The default timer runs every six hours. Forward focus changes to `server.window_focus(focused)` and wake events to `server.resume()`. Both check the configured interval and suppress retries for five minutes after an attempt. An interval of zero disables periodic and wake checks. Startup still loads the catalog. A failed download retains the last good file.

`CatalogOptions.pickers` accepts explicit `PickerRegistration` values, each with a unique opaque ID and a provider. A fresh cache on launch still triggers discovery for the supplied registrations. The `ephemeral` option skips account discovery. It does not change the storage lifetime of the caller's directory.

For ChatGPT, pass `.ChatGPT(payload)` with a provider list of model IDs under `data`. For Claude, pass `.Claude(items)` with the parsed picker entries. `server.picker_models(id)` returns in-memory, account-scoped display labels matched against the public registry. These labels do not grant access, add a connection, modify stored settings or make a model runnable. This API never invokes a subscription CLI. Supply no tokens, profile paths or vault records.

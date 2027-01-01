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

## Serve several clients

`HostEvents` sends the pushes of one host to every client that listens. Session events wait up to 16 ms and go out as one `event` push that holds an array. A client gets the streamed events of the open thread and of the threads that it works in. Any thread may call `push_event`.

~~~blood
let events = host.host_events()
defer host.close_events(move events)
let port = host.serve_port(server, events)
let reply = port.receive(mut server, events, frame)
for push in port.pushes(events) { deliver(push) }
port.close(events)
~~~

`receive` returns when the call ends. Read `pushes` from another task to show a turn while it runs.

### On a socket

`open_host_socket` listens on `host.sock` in the data directory, and only the user can open it. It needs the `DataLock` of the directory, so a socket that is already there belongs to a host that died and is replaced. The lines and the first message are those of Werk, so a Werk client can connect.

- `try_lock_data_dir` writes `host.lock` with the process ID and the start time of the computer. It returns the process ID of a live holder. A lock from a dead process, an earlier start or an interrupted write is taken over. `lock_data_dir` waits for a holder that is closing. Release the lock with `DataLock.release`.
- A `DataLock` also holds a kernel lock on `host.lock.guard`, which is never deleted. Only its holder writes `host.lock`. The system frees it when the process ends.
- `HostSocket.serve` runs until `stop` is set. A call that it received still runs, also when the client hangs up. A turn that still runs when it stops is cancelled.
- It runs up to eight turns at the same time. Two more workers take only the other calls, so a request to stop a turn does not wait for one.
- `connect_host_socket` waits five seconds for the greeting and refuses a host of another version. `invoke` and `listen` hand pushes to the listeners of `on`, with the events one by one. A line that is not JSON ends the connection, and the call fails.

Two facts for a client:

- As in Werk, a reply can arrive before events that still wait for their 16 ms frame, when the client does not show or follow their thread.
- The ninth turn waits until one ends.

The socket and the lock are not available on Windows. The desktop, the CLI and the server do not serve or use this socket.

## Read secrets of a host with a key

`KeyCipher` reads and writes the `k1:` values of a Werk host that has a 32-byte key and no keychain. Provide `KeyedWerkCipher` in place of the default Werk cipher. BloodyWerk keeps its own secrets in the keyring and does not fall back to this cipher.

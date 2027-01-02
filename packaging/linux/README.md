# BloodyWerk on Ubuntu 24.04

## Run the archive

Use the archive for your machine. Blood 0.0.25 defaults to x86-64-v3 (including
AVX2) on x86_64 and Armv8.2-A with dot product and LSE on aarch64. Check the
download against a checksum from a trusted release before extracting it.

```sh
name="BloodyWerk-linux-$(uname -m)"
sha256sum --check "$name.tar.gz.sha256"
tar -xzf "$name.tar.gz"
cd "$name"
./bin/werk --version
./bin/BloodyWerk
```

The desktop looks for a newer release, checks it against the published
SHA-256 and replaces this directory when you choose **Restart**. Keep your own
files elsewhere, because a directory with other entries does not update itself.
See [Self-update](../../packages/platform/README.md#self-update).

Keep the extracted directory together. The desktop uses its sibling `werk`
for local requests and finds wgpu-native in `../lib` relative to the executable.
The drawing libraries and the font of agent pages are in `share/bloodywerk/kit`,
two of them compressed. The terminal helper is `bin/bloodywerk-terminal`. The API server and web UI
are separate programs. Neither starts automatically. The compiler is only
needed for source builds.

The desktop needs X11 or Wayland, fonts and a working Vulkan driver. These
packages cover the Ubuntu runtime and common local tools. Mesa includes
lavapipe, a software Vulkan implementation for systems without a supported GPU.

```sh
sudo apt-get update
sudo apt-get install --no-install-recommends \
  ca-certificates curl git ripgrep procps openssl fontconfig fonts-dejavu-core \
  libfontconfig1 libfreetype6 libharfbuzz0b libwayland-client0 libxcb1 \
  libxcb-randr0 libxkbcommon0 libvulkan1 mesa-vulkan-drivers
```

Optional features use system tools. These include `bubblewrap` (`0.10+` with
`--bind-fd` / `--ro-bind-fd` at `/usr/bin/bwrap`) for sandboxed commands,
`libsecret-tools` with a running Secret Service for remote account sign-in,
`xdg-utils` for desktop links, `zenity` for supported platform
dialogs, `libglib2.0-bin` for trash, `libgdk-pixbuf2.0-bin` for thumbnails,
`lsof` for port discovery and `sqlite3` for setup databases. Connector secrets
and provider sign-ins are stored in the private profile rather than Secret
Service; see [connector storage](../../packages/connectors/README.md#authorization-and-lifecycle)
for profile storage, optional encryption keys and re-entering values from
earlier builds. Prefer a distribution-packaged Bubblewrap `0.10+`; Ubuntu 24.04
ships `0.9.0`, which lacks `--bind-fd`. A restricted kernel or container may
prevent Bubblewrap from creating namespaces. Keep the sandbox enabled. Blood's
Linux `ui.desktop` backend lacks several native integrations, including file
dialogs. Use the path entry where offered.

For an optional launcher, put the extracted `bin` directory on the desktop
session's `PATH` and copy the supplied `share/applications/bloodywerk.desktop`
and `share/icons/hicolor/scalable/apps/bloodywerk.svg` to the same relative
locations below `$HOME/.local/share` (starting at `applications/` and `icons/`).
The archive installs nothing automatically.

## Run the web UI locally

`bin/bloodywerk-web` serves one operator on a trusted computer. It uses
`/usr/bin/curl` to talk to the API server and renders HTML in Blood. The web
UI and server run without a display, Vulkan, Node or a static asset directory.
For web use alone, install `ca-certificates`, `curl`, `git` and `openssl`.

Run the following once to create two independent keys in a new private
directory outside any workspace. Keep these files for subsequent starts.
The API bearer authorizes access to the workspace. Only the separate
browser key belongs in the sign-in form.

```sh
(
  set -eu
  umask 077
  dir="$HOME/.bloodywerk-service"
  mkdir "$dir"
  openssl rand -hex 32 > "$dir/operator.token"
  openssl rand -hex 32 > "$dir/browser.key"
)
```

From the extracted archive, start the API server in one terminal. This
example uses a new local data directory and the default pairing mode.
The clean environment keeps other service and provider settings out of
both processes. No model turns are enabled by these commands.

```sh
env -i HOME="$HOME" PATH=/usr/bin:/bin \
  BLOODYWERK_TOKEN_FILE="$HOME/.bloodywerk-service/operator.token" \
  BLOODYWERK_DATA_DIR="$HOME/.bloodywerk-service/state" \
  ./bin/bloodywerk-server
```

From the same archive in a second terminal, start the web UI.

```sh
env -i HOME="$HOME" PATH=/usr/bin:/bin \
  BLOODYWERK_WEB_ENDPOINT=http://127.0.0.1:4317 \
  BLOODYWERK_WEB_TOKEN_FILE="$HOME/.bloodywerk-service/operator.token" \
  BLOODYWERK_WEB_ACCESS_KEY_FILE="$HOME/.bloodywerk-service/browser.key" \
  ./bin/bloodywerk-web
```

Open the printed address (by default `http://127.0.0.1:4318`) locally and
sign in with the contents of `browser.key`. Keep the token and key private.
Both files must be regular, single-link files with mode 0400 or 0600. The
browser connection uses plain HTTP on loopback. Do not forward the port or
expose it through a public proxy. Use Ctrl+C in each terminal to stop.
Signing out ends the browser session and leaves the API bearer valid.

## Build from the source checkout

Use a clean Ubuntu 24.04 amd64 or arm64 machine with the standard updates
and universe repositories enabled. Only the apt provisioning step uses root.
Ubuntu supplies Clang 19, the platform headers and the test tools. Package
patch levels follow Ubuntu updates. No third-party apt repository is needed.
On x86_64, the compiler itself requires x86-64-v3. Some emulators report
`x86_64` but expose only x86-64-v2. Setting `BLOOD_CPU=generic` affects the
generated program and leaves the compiler's own CPU requirement unchanged.

```sh
sudo ./scripts/linux/install-deps.sh
./scripts/linux/package.sh
```

`install-deps.sh` leaves Ubuntu's packaged `/usr/bin/bwrap` untouched on local
machines. To run Linux desktop sandboxed commands on Ubuntu 24.04, install a
package-managed Bubblewrap `0.10+` with `--bind-fd`, or opt in explicitly with
`sudo BLOODYWERK_INSTALL_BWRAP=1 ./scripts/linux/install-deps.sh` (which
replaces `/usr/bin/bwrap` with a SHA-256-verified Bubblewrap `0.11.0` build).

The package command installs the renderer locally, then calls
`scripts/build.sh all`. The shared build uses `scripts/bootstrap.sh` for the
pinned Blood 0.0.25 compiler, fetches the locked dependencies and builds all
five executables. To rebuild just the web UI, run `./scripts/build.sh web`.
The corresponding API command is `./scripts/build.sh server`.

## CI integration

After apt provisioning, run `./scripts/ci.sh` in a Git checkout for the full
CI job. This includes tests against the real helper binaries and requires
network access to verify the upstream Werk revision. To build and package
Linux separately, run these commands from the checkout root.

```sh
umask 022
./scripts/linux/setup.sh
export BLOOD_CC="$PWD/.local/linux-wgpu/bin/clang"
./scripts/build.sh all
./scripts/linux/package.sh --from-build
```

In GitHub Actions, persist `BLOOD_CC` between steps with
`echo "BLOOD_CC=$PWD/.local/linux-wgpu/bin/clang" >> "$GITHUB_ENV"`.
The wrapper must be in the installed SDK's `bin` directory so Blood accepts
the sibling `include` tree for the external UI package. The Linux driver
requires the renderer at compile time. Packaging also checks that the
desktop links wgpu-native, both display backends and the text libraries.

`--from-build` expects all five release executables in `build/bin`. It does
not rebuild them. Packaging strips staged copies, removes build-time search
paths and sets the desktop's ELF runpath to `$ORIGIN/../lib`. GNU tar and gzip
normalize file order, ownership and timestamps for repeatable archives of
the same inputs. Set `SOURCE_DATE_EPOCH` to use a specific Unix timestamp.
The default is zero.

Before writing `dist/BloodyWerk-linux-<arch>.tar.gz` and its `.sha256` file,
packaging extracts the archive into a new directory and runs the desktop
from that copy. The smoke check uses a temporary home, profile and project,
a private Xvfb display, and Mesa lavapipe. It checks live startup and
validates distinct dark and light PNGs rendered without a display. The
dark image is saved at `build/linux-smoke.png`. Run
`./scripts/linux/smoke.sh` to exercise `build/bin` directly, or supply an
extracted archive's `bin` directory as its only argument.

## Page kit provenance

`scripts/page-kit.sh` fetches Mermaid 11.17.2, elkjs 0.12.1 and Inter 5.3.0
from the npm registry, the versions pinned by Werk's lockfile. It checks each
archive against the lockfile's SHA-512 and each extracted file against its
SHA-256, again on every run, and packages the files unchanged. Their licenses
are in `notices/werk.txt`.

## Renderer provenance

The renderer comes from the official
[gfx-rs wgpu-native v29.0.1.1 release](https://github.com/gfx-rs/wgpu-native/releases/tag/v29.0.1.1).
The setup script pins each Linux release ZIP to its published SHA-256
digest before extraction. It checks the two headers and shared library
again on every run. A mismatch stops the build. Move the suspect
`.local/linux-wgpu` directory aside and inspect it before reinstalling.
The shared library is redistributed unchanged under the MIT option.
See `notices/wgpu-native-MIT.txt` in the archive.

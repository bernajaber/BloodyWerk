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

Keep the extracted directory together. The desktop uses its sibling `werk`
for local requests and finds wgpu-native in `../lib` relative to the executable.
The terminal helper is `bin/bloodywerk-terminal`. The separate
`bin/bloodywerk-server` needs its own configuration and does not start when
the archive is unpacked. The compiler is only needed for source builds.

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

Optional features use system tools. These include `bubblewrap` for sandboxed
commands, `libsecret-tools` with a running Secret Service for credential
storage, `xdg-utils` for desktop links, `zenity` for supported platform
dialogs, `libglib2.0-bin` for trash, `libgdk-pixbuf2.0-bin` for thumbnails,
`lsof` for port discovery and `sqlite3` for setup databases. A restricted
kernel or container may prevent Bubblewrap from creating namespaces. Keep
the sandbox enabled. Blood's Linux `ui.desktop` backend lacks several native
integrations, including file dialogs. Use the path entry where offered.

For an optional launcher, put the extracted `bin` directory on the desktop
session's `PATH` and copy the supplied `share/applications/bloodywerk.desktop`
and `share/icons/hicolor/scalable/apps/bloodywerk.svg` to the same relative
locations below `$HOME/.local/share` (starting at `applications/` and `icons/`).
The archive installs nothing automatically.

## Build from the source checkout

Use a clean Ubuntu 24.04 amd64 or arm64 machine with the standard updates
and universe repositories enabled. Only the apt provisioning step uses root.
Ubuntu supplies Clang 19, the platform headers and the test tools. Package
patch levels follow Ubuntu updates. No third-party apt repository is needed.

```sh
sudo ./scripts/linux/install-deps.sh
./scripts/linux/package.sh
```

The package command installs the renderer locally, then calls
`scripts/build.sh all`. The shared build uses `scripts/bootstrap.sh` for the
pinned Blood 0.0.25 compiler, fetches the locked dependencies and builds all
four executables. For a build with separate CI steps, use the following
commands from the checkout after apt provisioning.

```sh
./scripts/linux/setup.sh
export BLOOD_CC="$PWD/.local/linux-wgpu/bin/clang"
./scripts/bootstrap.sh
export PATH="$PWD/.local/toolchain:$PATH"
blood pkg fetch
blood --frozen check
blood --frozen lint
blood --frozen test --all-reaching
./scripts/build.sh all
./scripts/linux/package.sh --from-build
```

In GitHub Actions, persist `BLOOD_CC` between steps with
`echo "BLOOD_CC=$PWD/.local/linux-wgpu/bin/clang" >> "$GITHUB_ENV"`.
The wrapper must be in the installed SDK's `bin` directory so Blood accepts
the sibling `include` tree for the external UI package. The Linux driver
requires the renderer at compile time. Packaging also checks that the
desktop links wgpu-native, both display backends and the text libraries.

`--from-build` expects all four release executables in `build/bin`. It does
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

## Renderer provenance

The renderer comes from the official
[gfx-rs wgpu-native v29.0.1.1 release](https://github.com/gfx-rs/wgpu-native/releases/tag/v29.0.1.1).
The setup script pins each Linux release ZIP to its published SHA-256
digest before extraction. It checks the two headers and shared library
again on every run. A mismatch stops the build. Move the suspect
`.local/linux-wgpu` directory aside and inspect it before reinstalling.
The shared library is redistributed unchanged under the MIT option.
See `notices/wgpu-native-MIT.txt` in the archive.

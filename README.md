# Autodesk Fusion Installer for Linux

A private, source-based installer for Autodesk Fusion on Ubuntu. It is not a
single-file release: the entrypoint expects the adjacent `lib/` directory, so run
it from a checkout of this repository.

## Usage

### Supported systems

| System | Behaviour |
|--------|-----------|
| Ubuntu 22.04 LTS | Supported |
| Ubuntu 24.04 LTS | Supported |
| Ubuntu derivatives (`ID_LIKE=ubuntu`, Mint, Pop!_OS, Zorin, elementary) | Not officially supported; warns and continues |
| Other apt-based systems | Not officially supported; warns and continues best-effort |
| Non-apt systems | Aborts before making changes |

The installer is x86_64-only.

### Requirements

- `sudo` access for apt, WineHQ/Mozilla repository setup and system changes
- internet access for packages and downloads
- at least 10 GB free space in the installation filesystem
- more space for Wine/Proton source trees and builds
- a graphical session for running Fusion

### Running

```bash
./autodesk_fusion_installer_x86-64.sh --help
./autodesk_fusion_installer_x86-64.sh status
./autodesk_fusion_installer_x86-64.sh install
```

The default installation directory is `$HOME/.autodesk_fusion`. The default work
directory is the current directory (`$PWD`); see
[Work directory and artifacts](#work-directory-and-artifacts).

### Local checks

Run the minimal smoke test without network access or root privileges:

```bash
bash tests/smoke.sh
```

### Commands

| Command | Purpose |
|---------|---------|
| `install` | Install Fusion, configure its Wine/Proton prefix and desktop entries |
| `uninstall` | Remove an installation using its manifest |
| `build wine` | Build the patched Wine runtime used by `--runtime=wine-fix` |
| `build proton` | Build the patched Proton runtime |
| `status` | Show platform, paths, registry and manifest state |
| `doctor` | Check commands, manifest, prefix, runtime and registry consistency |
| `clean` | Remove work artifacts, caches or logs |

### Global options

| Option | Meaning |
|--------|---------|
| `--work-dir DIR` | Work root for sources, builds, downloads, logs and reports (default `$PWD`) |
| `--yes` | Answer all confirmations with yes |
| `--dry-run` | Print the planned actions without changing the system |
| `--verbose` | Show debug output and full summary lists in the terminal |
| `--quiet` | Suppress informational output |
| `--json` | Machine-readable output for `status` |
| `--no-color` | Disable colored output |
| `--log-file FILE` | Append plain-text log messages to `FILE` |
| `--offline` | Use only cached downloads |
| `--refresh` | Re-download cached files |

`--offline` and `--refresh` cannot be combined. `--yes` is the only
non-interactive switch; there is no separate `--non-interactive` flag.

### `install`

```bash
./autodesk_fusion_installer_x86-64.sh install [options]
```

| Option | Meaning |
|--------|---------|
| `--runtime RUNTIME` | `wine` (default), `wine-fix` or `proton` |
| `--proton-version V` | Proton build name; default `GE-Proton11-Fusion` |
| `--runtime-source S` | `auto` (default), `prebuilt` or `build` |
| `--runtime-dir DIR` | Where to store a standalone Proton runtime |
| `--dir DIR` | Installation directory; default `$HOME/.autodesk_fusion` |
| `--extensions LIST` | `all` or a comma-separated list of extension identifiers |
| `--gpu GPU` | `auto` (default), `nvidia`, `amd` or `intel` |
| `--firefox MODE` | `keep` (default) or `deb` |
| `--steam-dir DIR` | Explicit Steam installation directory |
| `--install-to-steam` | Copy the Proton runtime into a real Steam `compatibilitytools.d` |
| `--reuse-prefix` | Reuse an existing prefix (default) |
| `--reinstall-prefix` | Recreate the prefix from scratch |
| `--with-spacenavd` | Install and enable optional 3Dconnexion SpaceMouse support |
| `--set-default` | Make this installation the default `adskidmgr` MIME handler |

Runtime behaviour:

- `wine` uses the system Wine. If it is missing or older than 11.1, the
  installer offers to add the recorded WineHQ repository and install
  `winehq-staging`.
- `wine-fix` uses the patched Wine runtime in `$WORK_DIR/fusion-wine-build`.
  With `--runtime-source=auto` or `prebuilt`, a prebuilt archive can be
  downloaded; `--runtime-source=build` builds it locally.
- `proton` uses `$RUNTIME_DIR/<version>` (default
  `$INSTALL_DIR/runtime/<version>`). If it is absent, a prebuilt archive or a
  local build can be used. A real Steam installation is not required.
- `--install-to-steam` only copies into an existing real
  `compatibilitytools.d`. The installer never creates a fake Steam directory.

`--gpu` mapping: `nvidia` and `amd` select DXVK, `intel` selects OpenGL, and
`auto` inspects PCI devices (falling back to OpenGL).

`--firefox=deb` adds the Mozilla repository and pins its package priority, then
installs the DEB Firefox. An existing Snap Firefox is left installed; the DEB
package is preferred. Use `--firefox=keep` (default) to leave Firefox alone.

Extension identifiers:

| Identifier | Package |
|------------|---------|
| `CzechlocalizationforF360` | `Ceska_lokalizace_pro_Autodesk_Fusion.exe` |
| `HP3DPrintersforAutodesk®Fusion®` | `HP_3DPrinters_for_Fusion360-win64.msi` |
| `MarkforgedforAutodesk®Fusion®` | `Markforged_for_Fusion360-win64.msi` |
| `OctoPrintforAutodesk®Fusion360™` | `OctoPrint_for_Fusion360-win64.msi` |
| `UltimakerDigitalFactoryforAutodeskFusion360™` | `Ultimaker_Digital_Factory-win64.msi` |

Examples:

```bash
./autodesk_fusion_installer_x86-64.sh install --runtime wine
./autodesk_fusion_installer_x86-64.sh install --runtime wine-fix --dir "$HOME/.autodesk_fusion"
./autodesk_fusion_installer_x86-64.sh install --runtime proton \
    --proton-version GE-Proton11-Fusion
./autodesk_fusion_installer_x86-64.sh install --runtime proton \
    --runtime-source build
./autodesk_fusion_installer_x86-64.sh install --extensions all --with-spacenavd
```

### `uninstall`

```bash
./autodesk_fusion_installer_x86-64.sh uninstall --dir "$HOME/.autodesk_fusion"
./autodesk_fusion_installer_x86-64.sh uninstall --all
```

| Option | Meaning |
|--------|---------|
| `--dir DIR` | Installation to remove; defaults to `$HOME/.autodesk_fusion` |
| `--all` | Remove every registered installation |
| `--purge` | Also remove the work copy of the installation manifest |
| `--keep-prefix` | Preserve the Wine/Proton prefix while removing the rest |
| `--remove-packages` | Apply recorded `removePackages` undo actions |
| `--remove-system-changes` | Apply recorded system-file, repository, service, gsettings and architecture undo actions |

Default behaviour removes the installation directory, recorded desktop entries,
the `adskidmgr` MIME handler it installed and the registry entry. Package removal
and system-file reversion are opt-in. The manifest is archived under
`$XDG_STATE_HOME/autodesk-fusion/uninstalled/<installId>.manifest`.

`--dry-run` prints the installation, prefix and undo actions without changing
anything.

### `build`

```bash
./autodesk_fusion_installer_x86-64.sh build wine [--build-mode auto|native|container] [--jobs N] [--clean]
./autodesk_fusion_installer_x86-64.sh build proton [--build-mode auto|native|container] [--jobs N] [--clean]
```

- `build wine` installs the Wine build dependencies after confirmation, clones
  the matching Wine source branch, applies the Fusion patch, compiles and
  installs into `$WORK_DIR/fusion-wine-build`.
- `build proton` with `--build-mode=container` uses the upstream
  Docker/Podman/SteamRT build. `--build-mode=native` plans and installs the
  native build dependencies (i686 cross compiler, MinGW C/C++, `afdko`, ...) and
  then stops at a placeholder until the native spike below has been evaluated.
  `auto` uses the container when Docker or Podman is available, otherwise native.
- `--clean` removes the previous build directory before rebuilding.
- Existing build outputs are reused when present and `--clean` is not used.

Native Proton spike:

```bash
bash spike/proton-native/run.sh [SOURCE_DIR] [--jobs=N] [--fresh]
```

The spike is gitignored. It defaults to `$HOME/fusion-proton-source`, generates
a host Makefile with `CONTAINER := 1`, runs
`make -j<N> --output-sync=target redist`, and writes:

- `spike/proton-native/native-build.log`
- `spike/proton-native/native-build.previous.log` (rotated copy of the last run)
- `spike/proton-native/result.txt` (exit code, duration, jobs, artifact size, SHA-256)

`--fresh` deletes `spike/proton-native/build` first, `--jobs=N` overrides the
parallelism. A lock file (`spike/proton-native/.run.lock`) keeps a second run
out of the build directory: the Source Han font recipe moves `<target>.tmp`
into place, so two concurrent runs fail with bogus "No such file or directory"
errors. A run that aborts early rotates the previous log instead of truncating
it, so the evidence of the last real build survives.

A native Proton build uses the host toolchain instead of the Steam Runtime
image. Upstream CI installs only `ccache` and `fontforge-nox` on the host and
builds everything inside Docker, so a native build has to provide what that
image supplies. On Ubuntu 22.04/24.04 install the prerequisites with:

```bash
sudo apt-get update
sudo apt-get install -y afdko bison ccache cmake flex fontforge-nox \
    g++-i686-linux-gnu g++-mingw-w64-i686 g++-mingw-w64-x86-64 \
    gcc-i686-linux-gnu gcc-mingw-w64-i686 gcc-mingw-w64-x86-64 \
    libtool nasm ninja-build patch pkg-config python3 python3-fonttools rsync
```

The spike checks presence *and* usability: it compiles a trivial C/C++ program
with `gcc`, `i686-linux-gnu-gcc`, both MinGW C compilers and both MinGW C++
compilers (`-static-libgcc`, as used by `wine-mono`), so a toolchain that is
installed but cannot link is reported immediately instead of minutes into the
build. Notes:

- `dav1d`, `libsoup`, ... are built for i386 with the `i686-linux-gnu-gcc` cross
  toolchain (`i386-unix_TARGET` in `make/rules-common.mk`), not with `-m32`.
- `wine-mono` needs `i686-w64-mingw32-g++` and `x86_64-w64-mingw32-g++`. Without
  them its `configure` stops with "C compiler cannot create executables".
- The Source Han fonts need `afdko`, the Ume Gothic fonts need `ttx`. Ubuntu's
  `python3-fonttools` installs the `fontTools` module but no `ttx` console
  script, so the spike falls back to a wrapper around
  `python3 -m fontTools.ttx`.
- The Meson bundled in the Proton source (1.8.x) is used, because Ubuntu 22.04's
  apt Meson is too old for this tree.
- A failed run prints a deduplicated failure summary (first failure plus one line
  per distinct error) instead of only the last log lines.

### `status`, `doctor` and `clean`

```bash
./autodesk_fusion_installer_x86-64.sh status [--dir DIR] [--json]
./autodesk_fusion_installer_x86-64.sh doctor [--dir DIR]
./autodesk_fusion_installer_x86-64.sh clean [--artifacts|--cache|--logs|--all]
```

`status` shows the platform, work/install/runtime/state paths, the manifest state
and the registry. `--json` emits the same data as JSON.

`doctor` checks required commands, work-directory writability, manifest state,
prefix/runtime presence and registry entries pointing to missing directories. It
returns status 1 when issues are found.

`clean` removes work-root data only; it does not touch installation directories:

| Scope | Removes |
|-------|---------|
| `--artifacts` | `fusion-wine-source`, `fusion-wine-build`, `fusion-proton-source`, `fusion-proton-build` |
| `--cache` | `downloads/` |
| `--logs` | `logs/`, `reports/`, `manifests/` |
| `--all` | all of the above (default) |

### Work directory and artifacts

The work root defaults to `$PWD`; `--work-dir` overrides it. If the work root is
`$HOME`, the installer warns and asks for confirmation. `/` is rejected and the
nearest existing parent must be writable.

Artifacts are placed directly in the work root, without a wrapper directory:

```text
fusion-wine-source/
fusion-wine-build/
fusion-proton-source/
fusion-proton-build/
downloads/
logs/
reports/
manifests/
```

`downloads/` is the cache, including `<file>.meta` sidecars with source URL,
SHA-256, size and download timestamp. `reports/` contains full summary reports for
install, uninstall and build runs. `manifests/` contains work copies of
installation manifests.

The default installation directory is `$HOME/.autodesk_fusion`; registry and logs
for installations live there or in `$XDG_STATE_HOME/autodesk-fusion`.

### State, resume and reports

- Registry: `$XDG_STATE_HOME/autodesk-fusion/registry`
- State/journal: `$XDG_STATE_HOME/autodesk-fusion/`
- Install manifest: `$INSTALL_DIR/.installer/manifest`
- Work manifest copy: `$WORK_DIR/manifests/<installId>.manifest`
- Reports: `$WORK_DIR/reports/<timestamp>-<command>.txt`

Install steps are recorded in the manifest and skipped on a subsequent run when
they are already complete. Re-running `install` against the same directory and
runtime resumes the same installation ID. A different runtime creates a new ID.

Every install, uninstall and build run prints a summary on exit, including
partial or failed runs. It lists changed files, installed/removed packages,
system changes, artifacts and the next relevant paths. `clean` prints a summary
but does not write a new report into the directory it just cleaned.

### Download checksums and pinning

Artifact URLs are currently rolling. `downloadFetch` supports an optional
expected SHA-256 argument, but the standard artifact calls currently pass none.
The actual hash of every downloaded file is recorded in its `.meta` sidecar.

To pin a file, add the expected hash as the fourth argument to its
`downloadFetch` call in `lib/60_download.sh`, for example:

```bash
downloadFetch "FusionClientInstaller.exe" "$afiFusionInstallerUrl" \
    "$afiDownloadDir" "0123456789abcdef..."
```

A future CLI option may expose checksum pinning directly. Until then, pinning is
a source-level change, and the resolved URL/hash remains recorded in the cache
metadata (the manifest records the resulting artifact path).

### Exit codes

| Code | Meaning |
|------|---------|
| `0` | Success |
| `1` | Runtime/installation error or doctor findings |
| `2` | Invalid command line |
| `3` | Unsupported platform |
| `70` | Requested feature is a phase placeholder (for example native Proton builds) |

## Uninstalling a legacy installation

This guide is for installations created by the old upstream 2.1.5 setup script on
Ubuntu 22.04 or 24.04. The old script is not included in this repository; it can
be redownloaded from the upstream Codeberg project if you prefer its
`--uninstall` command. Otherwise follow the manual steps below.

### 1. Inventory the old installation

```bash
ls -la ~/.local/share/applications/wine/Programs/Autodesk
cat ~/.local/share/applications/wine/Programs/Autodesk/installs.log
for d in ~/.local/share/applications/wine/Programs/Autodesk/*/; do
    echo "== $d"; cat "$d/location.log" 2>/dev/null
done
ls -d ~/.autodesk* ~/fusion-* 2>/dev/null
ls -la ~/.steam/root/compatibilitytools.d 2>/dev/null
```

The old default installation directory was `~/.autodesk_fusion`; custom paths may
appear in `location.log`.

### 2. Remove Fusion installations, prefixes and desktop entries

```bash
rm -rf "$HOME/.autodesk_fusion"          # or the path from location.log
rm -rf ~/.local/share/applications/wine/Programs/Autodesk
rm -f ~/.local/share/applications/adskidmgr-opener.desktop
rm -f ~/.local/share/applications/wine-extension-*.desktop
rm -f ~/.local/share/applications/wine-protocol-fusion360.desktop
update-desktop-database ~/.local/share/applications 2>/dev/null || true
```

The old installer also registered `x-scheme-handler/adskidmgr`. If it is still
set, restore your preferred handler:

```bash
xdg-mime query default x-scheme-handler/adskidmgr
xdg-mime default <your-handler>.desktop x-scheme-handler/adskidmgr
```

Removing the handler files alone may leave a stale entry in
`~/.config/mimeapps.list`; remove that line manually if necessary.

### 3. Remove old Wine/Proton artifacts

```bash
rm -rf ~/fusion-wine-build ~/fusion-wine-source
rm -rf ~/fusion-proton-build ~/fusion-proton-source
rm -rf ~/.steam/root/compatibilitytools.d/GE-Proton11-Fusion
rm -f /tmp/wine-captionless-popups.patch
```

Only remove a `compatibilitytools.d` entry if the old installer created it.

### 4. Revert apt source changes manually

The old installer modified apt configuration. Do not use automated `sed` commands
here; inspect each file, change only the relevant line, save and exit.

#### Ubuntu 22.04: `/etc/apt/sources.list`

Open the file:

```bash
sudoedit /etc/apt/sources.list
```

The old installer uncommented `deb-src` entries for the Wine build dependencies.
Search for `deb-src`. For each line that was originally commented out, put a `#`
back at the beginning, for example:

```text
# deb-src http://archive.ubuntu.com/ubuntu jammy main restricted
```

Save and exit the editor. If you are unsure whether a line was changed by the
installer, compare it with a fresh Ubuntu 22.04 `sources.list` or with your
distribution's defaults.

#### Ubuntu 24.04: `/etc/apt/sources.list.d/ubuntu.sources`

Open the file:

```bash
sudoedit /etc/apt/sources.list.d/ubuntu.sources
```

Find entries that look like this:

```text
Types: deb deb-src
```

Change them back to:

```text
Types: deb
```

Save and exit. If your system still uses `/etc/apt/sources.list`, use the
22.04 instructions instead.

#### Remove WineHQ and Mozilla repository files

```bash
sudo rm -f /etc/apt/sources.list.d/winehq-*.sources
sudo rm -f /etc/apt/keyrings/winehq-archive.key
sudo rm -f /etc/apt/sources.list.d/mozilla.list
sudo rm -f /etc/apt/keyrings/packages.mozilla.org.asc
sudo rm -f /etc/apt/preferences.d/mozilla
sudo apt update
```

Remove the Mozilla files only if the old installer replaced Snap Firefox with
the DEB build.

### 5. Remove packages installed by the old installer (optional)

Inspect the apt history:

```bash
grep -nE 'wine|spacenavd|ccache|build-essential' /var/log/apt/history.log
```

Then remove the packages you no longer need, for example:

```bash
sudo apt remove --purge winehq-staging
sudo apt autoremove
```

Be careful with build dependencies: many of them are shared desktop packages.
Remove only packages you can identify as installed by the old installer, and do
not blindly remove `build-essential` or graphics libraries.

### 6. Revert architecture, services and desktop settings

```bash
# Only if no i386 packages remain installed.
dpkg --print-foreign-architectures
sudo dpkg --remove-architecture i386

sudo systemctl disable --now spacenavd
gsettings reset org.gnome.mutter check-alive-timeout

rm -f ~/.local/share/applications/adskidmgr-opener.desktop
rm -f ~/.local/share/applications/wine-extension-*.desktop
rm -f ~/.local/share/applications/wine-protocol-fusion360.desktop
update-desktop-database ~/.local/share/applications 2>/dev/null || true
```

`dpkg --remove-architecture i386` fails while i386 packages are installed; that
is expected. Revert the MIME handler as described in step 2.

### 7. What cannot be reverted with certainty

- The old installer did not keep backups of apt source files. Lines it changed
  may have been overwritten by later updates or manual edits.
- It deleted some existing Wine apt source entries and purged Wine packages
  without a backup (`rm /etc/apt/sources.list.d/wine*`, `apt remove wine* --purge`).
- Older package versions may no longer be available in the repositories.
- Removing or replacing Snap Firefox changed package state and may have left
  Snap user data behind.
- Older flows deleted apt keys with `apt-key del`; those keys cannot always be
  restored automatically.
- The old installer's `sed` changes were not recorded.
- Any changes made after the installation are outside its control.

### 8. Verify the cleanup

```bash
dpkg -l | grep -E 'wine|spacenavd' || true
apt-cache policy winehq-staging
ls -la /etc/apt/sources.list.d/
grep -R 'deb-src' /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null || true
systemctl status spacenavd --no-pager 2>/dev/null || true
gsettings get org.gnome.mutter check-alive-timeout
xdg-mime query default x-scheme-handler/adskidmgr
```

## Possible future implementations

- Native Proton builds, once `spike/proton-native/run.sh` has been evaluated.
- Checksum pinning through a CLI option and an offline/mirror mode.
- Tested support for more apt-based distributions, such as Debian and Linux Mint.
- Non-apt distributions remain explicitly out of scope.
- Localization; the current installer is English-only.
- CI and a more complete automated test suite.
- Containerized build and install workflows.
- Snapshot-based rollback and easier multi-install/default selection.
- A graphical front-end on top of the manifest/state layer.

## Project source

Upstream project:
<https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux>

This installer is a private rework; the original upstream script and its
documentation are not shipped in this repository. The native Proton spike is
intentionally gitignored under `spike/`.

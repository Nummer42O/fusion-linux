# Autodesk Fusion Installer for Linux

A source-based installer for Autodesk Fusion on Ubuntu, reworked from [cryinkfly/Autodesk-Fusion-360-on-Linux](https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux).
The original upstream script and its documentation are not part of this repository.

> **Disclaimer: AI-generated code.**
> This installer was written by an AI coding assistant (Cline) under human direction and is tested on the systems described below.
> Read what it does before you run it with `sudo`, and keep in mind that `--yes` turns every confirmation into an unattended change to your system.

## Installation

Check the requirements, clone the repository and run the smoke test; the installation itself is one `install` command, described in [Usage](#usage).
Re-running an installation is safe, it resumes at the first incomplete step.

### Requirements

| System | Behaviour |
|--------|-----------|
| Ubuntu 22.04 LTS | Supported |
| Ubuntu 24.04 LTS | Supported |
| Ubuntu derivatives (`ID_LIKE=ubuntu`, Mint, Pop!_OS, Zorin, elementary) | Not officially supported |
| Other apt-based systems | Not officially supported |
| Non-apt systems | Aborts before making changes |

The installer is x86_64-only.

- `sudo` access for apt, WineHQ/Mozilla repository setup and system changes
- at least 10 GB free space in the installation filesystem, more for source trees and builds
- a graphical session for running Fusion; Wine talks X11, so X11 or XWayland is required (see [Wayland and XWayland](#wayland-and-xwayland))
- for `--runtime proton`: Python 3.12+.
  The system `python3` is used when it is at least 3.12, otherwise the pinned CPython 3.12.16 is built with **`pyenv`**, which must be installed and in `PATH` (`$PYENV_ROOT/bin` and `~/.pyenv/bin` are probed as well; see [Build dependencies](#build-dependencies))
- for `--runtime proton`: 2–3 GB extra for the umu-launcher Steam Runtime, which is downloaded on first use
- for `--runtime wine-fix --runtime-source prebuilt`: glibc 2.38 or newer (Ubuntu 24.04), see [Runtime choices](#runtime-choices)
- for `build proton`: Docker (rootful or rootless) and ~9.5 GB for the SteamRT SDK image

#### Build dependencies

Two tools are **not** installed by the installer and must be present when they are needed: `pyenv` (only when the Proton runtime has to build CPython 3.12) and Docker (only for `build proton`).
Everything that is needed to *compile* — toolchain, cross compilers, development headers — is installed by the installer after one confirmation, and only the packages that are missing are handed to `apt-get` (see [Dependency installation](#dependency-installation)).

<details>
<summary>Wine runtime: the installer brings the toolchain</summary>

Building the patched Wine runtime needs a C/C++ toolchain with multilib support, bison, flex, ccache, gettext, pkg-config and the MinGW cross compilers (parts of Wine and its bundled `wine-mono` are built for Windows), plus several dozen development headers: X11/XCB, Wayland, Vulkan/OpenGL, ALSA, PulseAudio, CUPS, GnuTLS, fontconfig/freetype, the image libraries, SDL2 and a few more.
The installer lists the group, asks once, and installs only what is missing; a warm ccache then makes rebuilding a single driver a matter of seconds.
Source tree and build directory need a few GB in the work directory.

</details>

<details>
<summary>CPython 3.12 for the Proton runtime: install <code>pyenv</code> yourself</summary>

umu-launcher needs Python 3.12+.
When the system `python3` is older (Ubuntu 22.04 ships 3.10), the installer compiles the pinned CPython 3.12.16 with `pyenv` — but it does **not** install `pyenv`.
Install it the way its documentation describes (the `pyenv-installer` script or a distribution package), put it in `PATH`, and keep the default `$PYENV_ROOT` or export it: the installer probes `pyenv` in `PATH`, `$PYENV_ROOT/bin` and `~/.pyenv/bin`.
The headers CPython needs are part of the installer's package group, the build output goes to `logs/python-build.log` and takes a few minutes.

</details>

<details>
<summary>Proton builds: install Docker yourself</summary>

`build proton` and `install --runtime proton --runtime-source build` run the SteamRT 4 build container, so a working Docker daemon is required — rootful or rootless, both are detected and reported.
Podman and Docker wrappers are rejected on purpose, because the build scripts call `docker` directly.
The first build pulls the SteamRT SDK image (~9.5 GB); later builds reuse it unless `--remove-build-image` was used.

</details>

### Download

```bash
git clone https://github.com/Nummer42O/fusion-linux.git
cd fusion-linux
chmod +x autodesk_fusion_installer_x86-64.sh
```

Copying the entrypoint alone does not work: it sources `lib/`, `tests/` and the bundled files in `resources/`.
There are no packaged releases; updates are a plain `git pull`.

### Test

```bash
bash tests/smoke.sh
bash tests/lint.sh
```

The smoke suite needs neither network nor root.
It sources the library with a sandboxed `HOME` and asserts the CLI, state and manifest handling, launcher generation, package planning, patch bookkeeping, `show-changes` and the uninstall logic (currently 56 cases) — run it after a `git pull` and before reporting a problem.

`tests/lint.sh` runs `bash -n` and `shellcheck` over every script, one file at a time (about two seconds).
It exists because `shellcheck -x` never finishes on `tests/smoke.sh` with shellcheck 0.8: that file sources the large modules dozens of times, so it is linted without `-x` and with `SC2154,SC2034` excluded (the “assign globals, then source the libs in a subshell” pattern of the harness).
`shellcheck` has to be installed separately (`apt install shellcheck`).

A real installation is verified with `doctor`:

```bash
./autodesk_fusion_installer_x86-64.sh doctor --dir "$HOME/.autodesk_fusion"
```

## Usage

The base script provides multiple subcommands for (un)installation, building, etc. which can be invoked as follows:

```bash
./autodesk_fusion_installer_x86-64.sh --help
./autodesk_fusion_installer_x86-64.sh status
./autodesk_fusion_installer_x86-64.sh install --runtime wine-fix
```

The default installation directory is `$HOME/.autodesk_fusion`; the default work directory is `$PWD`, see [Work directory and artifacts](#work-directory-and-artifacts).
Their values are universsal for all subcommands and can be changed using the global arguments below.

### Commands

| Command | Purpose |
|---------|---------|
| `install` | Install Fusion, configure its Wine/Proton prefix and desktop entries |
| `uninstall` | Remove an installation using its manifest |
| `build wine` | Build the patched Wine runtime used by `--runtime=wine-fix` |
| `build proton` | Build the patched Proton runtime |
| `status` | Show platform, paths, registry and manifest state |
| `show-changes` | Show what an installation recorded, grouped and readable |
| `doctor` | Check commands, manifest, prefix, runtime and registry consistency |
| `clean` | Remove work artifacts, caches or logs |

### Global options

| Option | Meaning |
|--------|---------|
| `--work-dir DIR` | Work root for sources, builds, downloads, logs and reports (default `$PWD`); see [Work directory and artifacts](#work-directory-and-artifacts) |
| `--yes` | Answer all confirmations with yes |
| `--dry-run` | Print the planned actions without changing the system |
| `--verbose` | Show debug output and full summary lists in the terminal |
| `--quiet` | Suppress informational output |
| `--json` | Machine-readable output for `status` |
| `--no-color` | Disable colored output |
| `--log-file FILE` | Append plain-text log messages to `FILE` |
| `--offline` | Use only cached downloads, see [Downloads, checksums and pinning](#downloads-checksums-and-pinning) |
| `--refresh` | Re-download cached files |

> [!NOTE]
> `--offline` and `--refresh` cannot be combined.

### install

`install` is the main command for installation Autodesk Fusion and can run `build` automatically if required.
_This is probably what you want._

```bash
./autodesk_fusion_installer_x86-64.sh install [options]
```

| Option | Meaning |
|--------|---------|
| `--runtime RUNTIME` | `wine` (default), `wine-fix` or `proton`, see [Runtime choices](#runtime-choices) |
| `--proton-version V` | Proton build name, default `GE-Proton11-Fusion` |
| `--runtime-source S` | `auto` (default), `prebuilt` or `build`, see [Runtime choices](#runtime-choices) |
| `--runtime-dir DIR` | Where to store a standalone Proton runtime |
| `--idm-installer FILE` | Install this Identity Manager package (tar.xz or .exe) instead of downloading it, see [Sign-in requires the vendor Identity Manager](#sign-in-requires-the-vendor-identity-manager) |
| `--dir DIR` | Installation directory, default `$HOME/.autodesk_fusion` |
| `--extensions LIST` | `all` or a comma-separated list of identifiers, see [Extensions](#extensions) |
| `--gpu GPU` | `auto` (default), `nvidia`, `amd` or `intel`, see [GPU driver selection](#gpu-driver-selection) |
| `--firefox MODE` | `keep` (default) or `deb`, see [Firefox: DEB instead of Snap](#firefox-deb-instead-of-snap) |
| `--steam-dir DIR` | Explicit Steam installation directory |
| `--install-to-steam` | Copy the Proton runtime into a real Steam `compatibilitytools.d` |
| `--reuse-prefix` | Reuse an existing prefix (default) |
| `--reinstall-prefix` | Recreate the prefix from scratch |
| `--with-spacenavd` | Install and enable optional 3Dconnexion SpaceMouse support |
| `--no-dimmer` | Hide the black overlay Fusion draws behind its modal dialogs, needs `--runtime wine-fix`; stored in the manifest, see [The modal dimmer overlay](#the-modal-dimmer-overlay) |
| `--dimmer` | Show that overlay again, clears a stored `--no-dimmer` |
| `--set-default` | Make this installation the default `adskidmgr` MIME handler |

The steps run in a fixed order and are recorded in the manifest, so a re-run resumes where the last one stopped (see [State, resume and reports](#state-resume-and-reports)).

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

### uninstall

`uninstall` uses the installation manifest to undo the changes made to the system by the install command.
What exactly is removed can be toggled using arguments.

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
| `--remove-system-changes` | Apply recorded system-file, repository, service, gsettings and architecture undo actions; remove a Proton Python and the umu runtime provisioned by this installer |

Default behaviour removes the installation directory, the recorded desktop entries, the `adskidmgr` MIME handler it installed and the registry entry.
Package removal, system-file reversion and the removal of an installer-provisioned pyenv Python or umu runtime are opt-in.
What is recorded, what is archived and what a run may leave behind is described in [Uninstall records and leftovers](#uninstall-records-and-leftovers).
`--dry-run` prints the installation, prefix and undo actions without changing anything.

### build

`build` is a dedicated build command and is usually not required as it can be invoked by `install` automatically when required.
The command gives slightly better control over the build process and is meant for advanced users.

```bash
./autodesk_fusion_installer_x86-64.sh build wine [--jobs N] [--clean]
./autodesk_fusion_installer_x86-64.sh build proton [--jobs N] [--clean] [--remove-build-image]
```

| Option | Meaning |
|--------|---------|
| `--jobs N` | Parallel make jobs |
| `--clean` | Remove the previous build directory before rebuilding |
| `--remove-build-image` | Remove the SteamRT image this build used, see below |

- `build wine` installs the [Wine build dependencies](#build-dependencies) after confirmation, clones the matching Wine source branch, applies the bundled patches (see [Canvas rendering](#canvas-rendering-selection-highlights-and-picking)) and installs the result into `$WORK_DIR/fusion-wine-build`.
- `build proton` builds GE-Proton with the Fusion window patch inside the SteamRT container, so **Docker is required**.
  Only Docker is supported (rootful or rootless); Podman and other Docker wrappers are rejected.
  The mode is detected via `docker info` and reported, `docker` is passed to `configure.sh --container-engine`, and the first run pulls the SteamRT SDK image (~9.5 GB).
  The result is `<version>.tar.gz` in `$WORK_DIR/fusion-proton-build`.
- Existing build outputs are reused when present and `--clean` is not used.
- `--remove-build-image` removes the one SteamRT image that this build used after it completed successfully.
  The reference is resolved from the generated `Makefile` (`configure.sh` bakes `STEAMRT_IMAGE` into it, otherwise `Makefile.in`'s default applies) and written with its image ID to `$WORK_DIR/fusion-proton-build/.steamrt-image`, so a later run removes exactly that version even if the tag has moved since.
  Removal targets the image ID and falls back to the reference; nothing outside the `registry.gitlab.steamos.cloud/proton/steamrt` namespace is ever touched.
  It is opt-in because re-pulling costs ~9.5 GB of download, and a failed or interrupted build never removes the image.
  A kept image is recorded as an artifact (`docker-image:<ref>`) in the manifest; a removed image or one that was never pulled leaves no entry.
  Valid for `build proton` and for `install --runtime proton --runtime-source build`.

There is no native Proton build path.
It was prototyped and dropped: the host would have to replicate the whole SteamRT toolchain (i686 cross-GCC for the `dav1d`/`libsoup` i386 builds, MinGW C/C++ for `wine-mono`, `afdko`/fontTools for the bundled Windows fonts and the Meson bundled with the source), which is not worth the maintenance.
The former `--build-mode` switch is gone; it is reported like any other unknown option.

### status

`status` shows the platform, work/install/runtime/state paths, the manifest state and the registry.
`--json` emits the same data as JSON.

```bash
./autodesk_fusion_installer_x86-64.sh status [--dir DIR] [--json]
```

### show-changes

`show-changes` prints what an installation recorded, grouped by kind: steps, files
(by action), artifacts, packages, system changes and undo actions.
It is read-only — it writes neither to the manifest nor to the journal.

```bash
./autodesk_fusion_installer_x86-64.sh show-changes [--dir DIR | --all] \
    [--with-journal] [--verbose] [--json] [--disable-pager]
```

| Option | Meaning |
|--------|---------|
| `--dir DIR` | Installation to describe; default `$HOME/.autodesk_fusion` |
| `--all` | Describe every registered installation |
| `--with-journal` | Add the recorded history: per-entry events with their step, `[ok]`/`[changed]`/`[missing]` for files and `[present]`/`[missing]` for artifacts. Warns and continues when no journal exists |
| `--verbose` | Full ISO timestamps, recorded hashes, the prefix path and the installation directory per group |
| `--disable-pager` | Print directly instead of piping through `$PAGER` (or `less -R`) |
| `--json` | Machine-readable form of the same data |

`--dir` and `--all` cannot be combined.
Output longer than twice the terminal height (50 lines when the height is unknown)
is paged; `--json` and non-TTY output are never paged.
The file actions are the last recorded state per path, not a full history — that is
what `--with-journal` adds.

### doctor

`doctor` performs checks to ensure the installation can succeed or what current state the last installation left behind.
It returns status 1 when issues are found.

<details>
<summary>Unfold to see a comprehensive list of checks.</summary>

- required commands
- work-directory writability
- manifest state
- prefix/runtime presence
- the patched runtime
- the recorded Proton Python and its shim
- the umu bundle
- wrappers and Steam Runtime variant
- the Fusion client (`production/<hash>/Fusion360.exe`)
- the configured graphics driver
- the WebView2 runtime
- a leftover `bcp47langs` override
- whether `AFI_NO_DIMMER` is backed by a runtime that carries the patch
- the vendor Identity Manager
- registry entries pointing to missing directories

</details>
&nbsp;

```bash
./autodesk_fusion_installer_x86-64.sh doctor [--dir DIR]
```

What to do with a finding is described in [Diagnosing a failed launch](#diagnosing-a-failed-launch) and [Recovering from a broken installation](#recovering-from-a-broken-installation).

### clean

`clean` is intended to remove build artifacts, etc. but leaver the running installation intact.
This is especially useful when building wine-fix from source as the resulting source and build directories can take up multiple GB of storage but are no longer required after installation.

```bash
./autodesk_fusion_installer_x86-64.sh clean [--artifacts|--cache|--logs|--all]
```

| Option | Removes |
|-------|---------|
| `--artifacts` | `fusion-wine-source`, `fusion-wine-build`, `fusion-proton-source`, `fusion-proton-build` |
| `--cache` | `downloads/` |
| `--logs` | `logs/`, `reports/`, `manifests/` |
| `--all` | all of the above (default) |

It only ever touches the work root, never an installation: the prefix, Proton runtime, umu bundle and installed Fusion in `$INSTALL_DIR`, the umu Steam Runtime in `$XDG_DATA_HOME/umu` and the registry/journal in `$XDG_STATE_HOME/autodesk-fusion` are kept.
The authoritative manifest is `$INSTALL_DIR/.installer/manifest`, so `clean --logs` does not break a later resume.
Manifests are deleted last and only after checking that the record exists elsewhere — see [State, resume and reports](#state-resume-and-reports).
Which scope to pick is a matter of [Recovering from a broken installation](#recovering-from-a-broken-installation).

### Exit codes

| Code | Meaning |
|------|---------|
| `0` | Success |
| `1` | Runtime/installation error or doctor findings |
| `2` | Invalid command line |
| `3` | Unsupported platform |

The generated launcher and the Fusion wrappers use their own codes; see [Diagnosing a failed launch](#diagnosing-a-failed-launch).

## Documentation

Behaviour that is worth knowing before or after an installation: why the installer does things the way it does, which parts of a Fusion installation are fragile under Wine, what a run can leave behind and how to recover from a broken state.

- [Runtime choices](#runtime-choices)
- [Wayland and XWayland](#wayland-and-xwayland)
- [Proton runtime and umu-launcher](#proton-runtime-and-umu-launcher)
- [Python for the Proton runtime](#python-for-the-proton-runtime)
- [GPU driver selection](#gpu-driver-selection)
- [Extensions](#extensions)
- [Firefox: DEB instead of Snap](#firefox-deb-instead-of-snap)
- [Dependency installation](#dependency-installation)
- [Windows components (winetricks)](#windows-components-winetricks)
- [DLL overrides](#dll-overrides)
- [Wine's desktop integration](#wines-desktop-integration)
- [Client installation and the webdeploy streamer](#client-installation-and-the-webdeploy-streamer)
- [Sign-in requires the vendor Identity Manager](#sign-in-requires-the-vendor-identity-manager)
- [Canvas rendering: selection, highlights and picking](#canvas-rendering-selection-highlights-and-picking)
- [Window frames on Proton](#window-frames-on-proton)
- [The modal dimmer overlay](#the-modal-dimmer-overlay)
- [Data Panel and Notification Area on Wine](#data-panel-and-notification-area-on-wine)
- [Diagnosing a failed launch](#diagnosing-a-failed-launch)
- [One installation at a time](#one-installation-at-a-time)
- [Uninstall records and leftovers](#uninstall-records-and-leftovers)
- [Work directory and artifacts](#work-directory-and-artifacts)
- [State, resume and reports](#state-resume-and-reports)
- [Downloads, checksums and pinning](#downloads-checksums-and-pinning)
- [Recovering from a broken installation](#recovering-from-a-broken-installation)
- [Removing a legacy installation](#removing-a-legacy-installation)

### Runtime choices

`wine` uses the system Wine.
If it is missing or older than 11.1, the installer offers to add the recorded WineHQ repository and install `winehq-staging`.
It carries none of the bundled patches, so it is the least capable choice.

`wine-fix` uses the patched Wine runtime in `$WORK_DIR/fusion-wine-build`.
`--runtime-source=build` compiles it locally, `prebuilt` downloads a prepared archive, `auto` (default) picks whichever works here: the prebuilt archive is linked against **glibc 2.38** (Ubuntu 24.04 and newer), so on older systems `auto` builds instead of downloading, and an explicit `prebuilt` fails with a hint rather than a linker error.
The archive is pinned to release `Version_3` and verified by SHA-256.

The runtime also stages `wine-gecko-2.47.4-x86_64.msi` in its `share/wine/gecko/` directory (pinned URL and SHA-256, ~51 MB): Wine installs the addon from there instead of interrupting the client installation with a "Gecko is not installed" dialog, and Fusion's streamer needs it — without Gecko its HTML view crashed in `nujsbridgepythonextension10.pyd` and left a `backtrace.txt` in the prefix.
Only the 64-bit addon is staged, which is all Fusion uses; 32-bit applications would still be asked.
System `wine` and Proton are not touched.

`proton` uses `$RUNTIME_DIR/<version>` (default `$INSTALL_DIR/runtime/<version>`).
If it is absent, a prebuilt archive or a local build can be used.
Proton runs through **umu-launcher**, see [Proton runtime and umu-launcher](#proton-runtime-and-umu-launcher).

`--install-to-steam` only copies into an existing real `compatibilitytools.d`; the installer never creates a fake Steam directory.

How the three runtimes look and behave in practice, with the reasoning in the linked sections:

| | `wine` | `wine-fix` | `proton` |
|---|---|---|---|
| Window frames | GNOME | GNOME (stock Wine honours `Decorated=Y`) | Windows-style, see [Window frames on Proton](#window-frames-on-proton) |
| Selection rectangles, picking | one frame behind | correct | one frame behind, unpatched like `wine` |
| Edge highlight | only on the DXVK canvas, and late | only on the DXVK canvas, correct | only on the DXVK canvas, and late |
| Data Panel, Notification Area | render (DXVK is installed into the prefix) | render | render (DXVK ships with Proton) |
| Modal dimmer behind “New Design” | black rectangle | black rectangle, `--no-dimmer` hides it | black rectangle |

The canvas rows assume the driver `--gpu` selects: the highlight is a DXVK-path feature, so `--gpu intel` (OpenGL) means no highlight on any runtime.
Only the `wine-fix` column was measured directly; the `wine` and `proton` columns follow from the patches they do not carry.
See [Canvas rendering](#canvas-rendering-selection-highlights-and-picking), [The modal dimmer overlay](#the-modal-dimmer-overlay) and [Data Panel and Notification Area on Wine](#data-panel-and-notification-area-on-wine) for the details and the measurements.

### Wayland and XWayland

Fusion runs on a Wayland desktop through **XWayland**.
The patched Wine runtime is built with the X11 driver only (`winex11.drv`); Wine's experimental Wayland driver is not built and Fusion is not supported on it.
On a Wayland session XWayland provides `DISPLAY` (typically `:1` under mutter), so the installer and the launcher need no extra configuration — but XWayland has to be running: `echo "$DISPLAY"` must print something like `:1`, otherwise the prefix and Identity Manager steps have no display and fail.
The offscreen-swap fix in the patched runtime applies to this path as well, since XWayland is still X11.

### Proton runtime and umu-launcher

GE-Proton is built in the SteamRT 4 SDK and its binaries require the matching Steam Runtime (glibc 2.38+ on current builds).
Running the Proton binary directly fails on older hosts such as Ubuntu 22.04 with `version 'GLIBC_2.38' not found`.
The installer therefore runs Proton through **umu-launcher 1.4.4**, the upstream-supported way to use GE-Proton outside Steam:

- the pinned umu zipapp is downloaded once and installed in `$INSTALL_DIR/umu/umu-run`;
- `$INSTALL_DIR/bin/autodesk_fusion_umu.sh` sets the umu environment (`WINEPREFIX`, `PROTONPATH`, `GAMEID`) and executes the zipapp;
- `$INSTALL_DIR/bin/autodesk_fusion_proton.sh` accepts the Proton CLI shape (`run <exe> ...`) used by the generated launchers and forwards to umu;
- the first Proton run downloads the Steam Runtime required by this Proton build into `${XDG_DATA_HOME:-$HOME/.local/share}/umu` (roughly 2–3 GB).

The host interpreter for umu is resolved separately, see [Python for the Proton runtime](#python-for-the-proton-runtime).

The first Proton run asks before downloading the Steam Runtime (unless `--yes` is given). umu selects the container from the Proton build's `toolmanifest.vdf`: the installer reads `require_tool_appid` and maps it to the runtime variant (`4183110` → `steamrt4`).
A build without that field would be executed on the host loader instead — the glibc failure — so the install step fails with an explanation instead of silently running broken.
The variant is recorded as `umuRuntimeAppid`/`umuRuntimeVariant`, reported by `status`, and checked by `doctor` together with `mtree.txt.gz` in `$XDG_DATA_HOME/umu/<variant>`.
`doctor` also warns when unprivileged user namespaces are disabled, because the container cannot start without them.

### Python for the Proton runtime

The system `python3` is used when it is at least 3.12; otherwise the pinned CPython 3.12.16 is compiled with `pyenv` (which must be installed and in `PATH`, with `$PYENV_ROOT/bin` and `~/.pyenv/bin` also probed).
Its apt build dependencies are a separate, confirmed package group (see [Build dependencies](#build-dependencies)).
The interpreter is exposed through `python3`/`python` shims in `$INSTALL_DIR/bin`, and the umu wrapper uses the shim.
The manifest records `pythonVersion`, `pythonInterpreter`, `pythonManaged`, `umuVersion` and `umuRuntimePath`; `status` and `doctor` report them.

A Python version provisioned by the installer is recorded as an artifact and as an undo entry.
`uninstall --remove-system-changes` removes it only when this installer created it and no other registered installation uses it; the same switch removes the umu runtime if this installer created it and it is not shared with another registered installation.
The umu data directory is shared by umu-launcher, so the installer cannot see non-installer umu users; remove it manually if other applications rely on it.
`--offline` cannot download the umu zipapp or the Steam Runtime when they are missing; `python-build` output is written to `$WORK_DIR/logs/python-build.log`.

### GPU driver selection

`--gpu` decides the **canvas** driver Fusion is configured for, not which driver wine uses for everything: `nvidia` and `amd` select DXVK (`VirtualDeviceDx11`), `intel` selects OpenGL (`VirtualDeviceGLCore`), and `auto` inspects the PCI devices reported by `lspci` (falling back to OpenGL).
In `auto` mode a **dedicated GPU is preferred over an integrated one** — NVIDIA, then AMD, then Intel — because a hybrid laptop lists its iGPU first and taking the first match would pick that.
The summary reports the decision, for example `GPU driver selection: DXVK (NVIDIA)`; use `--gpu` to override it.

The panels need DXVK in the prefix regardless of this choice, see [Data Panel and Notification Area on Wine](#data-panel-and-notification-area-on-wine).
Which canvas renders correctly is described in [Canvas rendering](#canvas-rendering-selection-highlights-and-picking).

### Extensions

`--extensions all` installs every entry below, or pass a comma-separated list of identifiers:

| Identifier | Package |
|------------|---------|
| `CzechlocalizationforF360` | `Ceska_lokalizace_pro_Autodesk_Fusion.exe` |
| `HP3DPrintersforAutodesk®Fusion®` | `HP_3DPrinters_for_Fusion360-win64.msi` |
| `MarkforgedforAutodesk®Fusion®` | `Markforged_for_Fusion360-win64.msi` |
| `OctoPrintforAutodesk®Fusion360™` | `OctoPrint_for_Fusion360-win64.msi` |
| `UltimakerDigitalFactoryforAutodeskFusion360™` | `Ultimaker_Digital_Factory-win64.msi` |

### Firefox: DEB instead of Snap

`--firefox=deb` adds the Mozilla repository and pins its package priority, then installs the DEB Firefox.
An existing Snap Firefox is left installed; the DEB package is preferred.
Use `--firefox=keep` (default) to leave Firefox alone.
The sign-in round trip needs a browser that hands an `adskidmgr://` URI to the desktop handler, see [Sign-in requires the vendor Identity Manager](#sign-in-requires-the-vendor-identity-manager).

### Dependency installation

The `dependencies` step only hands **missing** packages to `apt-get`: it checks each package with `dpkg-query` first and drops what is already installed.
When nothing is missing the step prints `All <group> packages are already installed; nothing to do.` and does not call `apt-get` at all — so no `sudo` password is needed on a re-run or on a second installation on the same machine.
The undo entry for `uninstall --remove-packages` records exactly the packages that were installed, never the whole group.

The groups are the core runtime tools, the optional `spacenavd` support (`libspnav0`, a running `spacenavd` service), the build groups listed under [Build dependencies](#build-dependencies) and, only for `--runtime wine`, `winehq-staging` from the recorded WineHQ repository.

### Windows components (winetricks)

The prefix is configured with `winetricks` in groups, each with its own log and a 40-minute timeout (`afiWineToolsTimeoutSec`):

| Group | Log | Verbs |
|-------|-----|-------|
| sandbox | `logs/winetricks_sandbox.log` | `sandbox` |
| .NET | `logs/winetricks_dotnet.log` | `dotnet20 dotnet48` |
| components | `logs/winetricks_components.log` | `atmlib gdiplus corefonts cjkfonts msxml4 msxml6 vcrun2022 fontsmooth=rgb winhttp win10` |
| follow-ups | `logs/winetricks_cjkfonts_2.log`, `logs/winetricks_win11.log` | `cjkfonts`, `win11` |

`dotnet20` is installed before `dotnet48` because the .NET 4.x installers need it (wine bug 41727).
The Microsoft installers inside the prefix can still open their own windows, and some of them wait for a click.
A group that hits the timeout, or that fails, aborts the step with a message naming the log; dismissing the dialog and re-running `install` resumes at the same step.
`logs/winetricks_dotnet.log` is the file to look at when a `.NET Framework 4.0` dialog appears.

The `sandbox` verb runs winetricks' `isolate_home`, which replaces every symlink below `drive_c/users/<user>` that points into `$HOME` with a real, empty directory.
The `Downloads` entry in the prefix is such a symlink, so the installer creates it **after** the winetricks groups, immediately before the WebView2, client and extension steps (each of those steps also re-asserts it).
That way `C:\users\steamuser\Downloads` resolves to `$WORK_DIR/downloads`.
A real `Downloads` directory that winetricks left behind is moved aside as `Downloads.afi-backup-<timestamp>` rather than deleted.

DXVK is installed in its own step after `winetricks`, see [Data Panel and Notification Area on Wine](#data-panel-and-notification-area-on-wine).

### DLL overrides

A separate `overrides` step applies the Wine DLL overrides and the X11 driver settings, and records `system.overrides=applied` in the manifest.
It runs after `winetricks` and before the client installation, and its check re-runs it when the overrides are missing.

The installer deliberately does **not** set the `bcp47langs` override.
Upstream used `bcp47langs=""` as a Wine < 11 workaround, but an empty override *disables* the DLL, and Wine 11 implements `bcp47langs`.
With it disabled, Fusion's language/region lookup returns null while the "Application Ready" task runs, which crashes `NsTypes10.dll` with `0xC0000005` — the launcher then exits with code **5** and Fusion shows its Service Utility.
On a resumed `install` the override step deletes a leftover `bcp47langs` key, so existing prefixes are repaired automatically; `doctor` also reports it.
To fix a prefix by hand:

```bash
~/.autodesk_fusion/bin/autodesk_fusion_umu.sh \
    reg delete "HKCU\Software\Wine\DllOverrides" /v bcp47langs /f
```

### Wine's desktop integration

The same step disables Wine's own desktop integration.
`winemenubuilder.exe` turns Windows URL-protocol and file-type registrations into `.desktop` files, and for Fusion that produces a **second launcher** that is easy to mistake for ours:

```
[Desktop Entry]
Name=NLauncher Application
MimeType=x-scheme-handler/fusion360;
Exec=env "WINEPREFIX=…/wineprefixes/default" wine start %u
```

It is the *exe's* version name, `wine start %u` cannot start Fusion through our launcher, and it appears next to the `Autodesk Fusion (<install id>)` entry the installer writes.
The override is therefore set to an empty value (which *disables* the DLL, the same mechanism that made `bcp47langs` crash), and the `overrides` step removes what earlier sessions produced:

- `~/.local/share/applications/wine-protocol-fusion360.desktop`
- `wine-extension-{cam360,f2d,f2t,f3d,f3z,fbrd,flbr,fsch}.desktop`
- the `wine/Programs/Autodesk` menu entry with its `.directory` and the merged `~/.config/menus/applications-merged/wine-Programs-Autodesk-Autodesk Fusion.menu`

Handlers for other file types (`wine-extension-pdf.desktop` and friends) are left alone.
Installations created before this change re-run the step once, because `installOverridesCheck` requires the `system.menu-integration=winemenubuilder disabled` marker; a plain `install` therefore cleans an existing desktop up.
To remove a stale file by hand:

```bash
rm -f ~/.local/share/applications/wine-protocol-fusion360.desktop
```

### Client installation and the webdeploy streamer

`FusionClientInstaller.exe` is a self-extracting bootstrap for Autodesk's webdeploy streamer (`streamer.exe`).
The streamer installs or repairs the production tree and writes `FusionLauncher.exe.ini`; only then is Fusion launchable.
A silent pass (`--quiet`) can finish while the streamer is still incomplete: the ini stays the 154-byte “place-holder” text, the production tree is missing components and Fusion stops at “Loading additional modules”.

The client step therefore verifies the launcher configuration after the two silent passes and, when it is still missing, runs the installer once **without `--quiet`** — the “Autodesk Application Installer” window — and polls for the ini: as soon as it is configured (or the process exits) that pass is stopped, because it can otherwise end in `VersionExists: No need to update` and then leave its window open, idling until the timeout (observed on a Wayland installation, where the tree was complete after 12 minutes but the step kept waiting).
If the ini never appears, the step fails and points at `logs/FusionClientInstaller_3.log` and the streamer log inside the prefix.
A repair can take 15 minutes or more.
The step's check re-runs it on a later `install` when the ini is still a placeholder or `Fusion360.exe` is missing, so an existing, silently broken installation is repaired without `--clean` or a new prefix.

Stopping that pass by its wine wrapper is not enough: the Windows-side `streamer.exe` keeps running and holds an “Autodesk Application Installer” window (866×539, parented to a gnome-shell proxy window) that cannot be closed and survives the whole installation.
The client step therefore ends with `installStopInstallerLeftovers`, which stops `streamer.exe`, `FusionClientInstaller.exe` and `ADPClientService.exe` **scoped to this prefix** (`WINEPREFIX` in `/proc/<pid>/environ`), so a second installation or a running Fusion is never touched.
`installRun` calls it once more at the very end to also cover a resumed run whose earlier attempt was interrupted.

The generated launcher prefers `FusionLauncher.exe` when its ini is configured and falls back to `Fusion360.exe` otherwise.

### Sign-in requires the vendor Identity Manager

A browser sign-in only completes with the **Identity Manager installed as a separate package** in the prefix.
Fusion ships its own copy of the Identity Manager (`webdeploy/production/<hash>/Autodesk Identity Manager`), but that copy ships `AdskIdentityManager.config` with

```
"quitOnIdle": true
"quitOnIdleDelay": "P0Y0M0DT0H0M1S"     <- one second
```

so the SSO server exits about a second after its last client disconnects.
The browser login takes longer than that, so the callback arrives when no server is listening and the code is dropped:

```
Custom URI: Found valid http route: /login
Send oauth2 code skipped. No SSO server is running.
```

The vendor package (`Identity Manager <version> English-US 64-Bit (Windows)`, the build the installer provisions is **1.19.2**, the same one Windows uses) installs to `C:\Program Files\Autodesk\AdskIdentityManager\<version>` with `quitOnIdleDelay = P0Y0M0DT0H5M0S` (five minutes) and registers `HKLM\SOFTWARE\Autodesk\AdskIdentityManager`.
`AdskIdentitySDK` prefers that path, so Fusion uses the vendor copy — exactly as it does on Windows:

```
Getting latest AdskIdentityManager path from registry: C:\Program Files\Autodesk\AdskIdentityManager\1.19.2.0
Found SSO server app at .../1.19.2.0/AdskIdentityManager.exe
```

The `idm` step provisions it for every runtime (Proton through umu, otherwise plain Wine): the payload is fetched from Autodesk's public fulfilment CDN and installed unattended.
The path is pinned by the component's UPI2, carries no account or token and is verified by SHA-256, exactly like the other pinned artefacts:

```
https://dds.autodesk.com/NetSWDLD/ODIS/prd/1.0/IDSDK/DA0DAFFC-6DE7-399A-9FC9-0D1456C9D809/pkg.identity_manager.tar.xz
```

The archive holds a single file (`x64/AdskIdentityManager/AdskIdentityManager-Installer.exe`), which the installer runs with `--mode unattended`.
It stages that binary inside `drive_c/temp` and starts it from there: the InstallBuilder payload crashes when Wine cannot map the caller's working directory (`could not open working directory`), which is the case for a run started from a host directory.
This needs a display, so run the installation from your desktop session.
To use a package you already have (Autodesk Account → Product Updates → *Identity Manager*, 220 MB) pass `--idm-installer FILE`; a `.exe` is used directly, a `tar.xz` is extracted first.

The step is idempotent: it is skipped once `Program Files/Autodesk/AdskIdentityManager/<version>/AdskIdentityManager.config` exists, and it runs again after a `clean`-style reset or a new prefix.

Do **not** edit `AdskIdentityManager.config` by hand: it is signed, and any change makes the identity manager log `Verification failed … BCryptVerifySignature failed: 0xc000a000`.

#### The callback must reach the running container

Even with the vendor Identity Manager, the `adskidmgr://` callback has to reach the container Fusion runs in.
A second `umu` invocation cannot start while Fusion's container is up — it hangs during container startup, whatever the executable (reproducible with `cmd.exe`).
The generated `bin/autodesk_fusion_idm.sh` therefore looks up the container's D-Bus name with `steam-runtime-launch-client --list` and runs the Identity Manager inside the existing container:

```
steam-runtime-launch-client --bus-name=com.steampowered.App0 -- \
    <runtime>/proton runinprefix .../AdskIdentityManager.exe 'adskidmgr:/login?code=…'
```

The launcher exports `UMU_CONTAINER_NSENTER=1` so the container publishes that bus name.
A successful callback looks like this in `IdServices.log`:

```
Sending oauth2 code signal to all 1 SSO server processes
Custom uri query signal received from another process through AdOAuth2Code-<pid>
```

Everything after that is Fusion's own token exchange (`GetOAuth2AccessToken … Succeeded, status = 1000`).
When two installations are registered, both provide an `adskidmgr` handler; the desktop may then ask which one to use, and the entry carrying the install id of the installation you are signing in to completes the round trip.

### Canvas rendering: selection, highlights and picking

Fusion's canvas is a child window, so Wine renders it offscreen and copies it into the top-level window after each swap.
In Wine's EGL path that copy happened right after `eglSwapBuffers`, before the X server had applied the new frame, so the copy showed the *previous* one.
Fusion only redraws on input, which is why selection rectangles lingered, sketch-plane picking felt offset and edge highlights appeared one frame late (reported upstream as [#723](https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux/issues/723), related to #686).

The `wine-fix` runtime therefore carries the following bundled patches (`resources/wine-patches/`, applied by `buildWine`):

| Patch | Effect |
|---|---|
| `wine-offscreen-swap-sync.patch` | completes an offscreen EGL swap before Wine copies it to the parent window — rectangles and picking are correct on the OpenGL canvas |
| `win32u-vulkan-wait-for-present.patch` | the same for the Vulkan/DXVK present path, which is what the canvas uses with `--gpu nvidia`/`--gpu amd` |
| `winex11-owned-toolwindow-not-fullscreen.patch` | an owned tool window that covers the monitor (Fusion dims its main window while a modal dialog is open) is no longer treated as fullscreen and raised above the dialog, which used to leave a black, unclosable rectangle |
| `winex11-raise-managed-windows.patch` | Fusion raises its modal dialog above the dimming overlay with `SWP_NOACTIVATE`; that pure z-order change never reached X, so the overlay stayed on top and the dialog was invisible (the black box on “New Design”) |
| `winex11-owned-tool-windows.patch` | owned tool windows become **managed** windows (and get the utility type), so the window manager can keep palettes and dialogs in order. This replaces `wine-captionless-popups.patch`, which made them override-redirect |
| `server-expose-keep-owned-above-owner.patch` | an expose no longer lifts an owner above its own owned windows, and a disabled owner (the main window while a modal dialog is open) is not lifted at all |
| `winex11-hide-dimmer-overlay.patch` | optional (`install --no-dimmer`): the translucent black overlay Fusion puts behind a modal dialog is given an empty bounding shape, so the dialog sits on the normal window instead of a black rectangle. See [The modal dimmer overlay](#the-modal-dimmer-overlay) for the risks |

The first is adapted from cryinkfly/Autodesk-Fusion-360-on-Linux#723, the others come from the Lolig4 fork whose runner this installer also uses.
That fork replaces the older `wine-captionless-popups.patch` by `winex11-owned-tool-windows.patch`, so a source tree that still carries the old patch gets it reversed before the bundled set is applied (see `patchRemoveObsoleteCaptionless`).
Proton builds do not carry these patches yet.

One gap remains, and it depends on the canvas driver:

| Canvas | `--gpu` | Selection rectangles / picking | Edge highlight |
|---|---|---|---|
| OpenGL (`VirtualDeviceGLCore`) | `intel` | correct | **not drawn** |
| DXVK (`VirtualDeviceDx11`) | `nvidia`, `amd` | correct | drawn |

If edge highlighting matters to you, stay on the DXVK canvas (`--gpu nvidia`/ `--gpu amd`); if you want to avoid DXVK on the canvas, use `--gpu intel`.
The selection display style (`Simple`) and anti-aliasing were both ruled out as causes of the missing highlight.

### Window frames on Proton

Under the Proton runtime Fusion's window has a Windows-style frame instead of the GNOME one, and the same applies to every Wine window in the prefix (a test with `notepad.exe` behaves identically).
This is Proton's design, not a regression:

- the window asks the window manager for **no decorations** (`_MOTIF_WM_HINTS` → `decorations = 0`) and has no `_NET_FRAME_EXTENTS`, so GNOME leaves it alone and Wine draws the frame itself;
- Proton patches the “let the window manager decorate” path out of its X11 driver.
  `strings files/lib/wine/x86_64-unix/winex11.so` still contains `Managed`, `UseTakeFocus`, `GrabFullscreen` and `ScreenDepth`, but **no** `Decorated` — so the `Decorated=Y` entry this installer writes is inert under Proton and only takes effect with plain Wine (`--runtime wine-fix`).

There is no supported switch for this: GNOME honours the hint, and rewriting `_MOTIF_WM_HINTS` at runtime does not make mutter re-evaluate the window (it is only read when the window is managed).
Native borders therefore require the `wine-fix` runtime, which uses stock Wine and respects `Decorated=Y` — or simply accepting Proton's frames.

### The modal dimmer overlay

Behind “New Design” and “Open File” Fusion lays a full-size, translucent black owned window (layered, `LWA_ALPHA`, alpha 76) that dims the main window.
Under Wine on a compositing desktop it stays opaque, so the dialog sits on a black rectangle.
Observed behaviour worth knowing before trying to fix it:

- the overlay is a separate top-level window, 1920×1126 in the test setup, `WM_TRANSIENT_FOR` the main window, with `_NET_WM_WINDOW_OPACITY` set to `0x0` — yet still black, because the value is written **before** mutter manages the window and mutter only reacts to later changes;
- unmapping the window at that point is a no-op (Wine maps it afterwards);
- Fusion re-applies a window region to the overlay while resizing, which puts a full shape back.

`winex11-hide-dimmer-overlay.patch` therefore recognises the overlay (`AFI_NO_DIMMER` set, `LWA_ALPHA`, alpha 76) and gives it an **empty `ShapeBounding` region**, re-applying it from `sync_window_region` and `sync_empty_window_shape` so a later region update cannot undo it.
The window stays mapped and layered, so its Win32 state — and with it Fusion's modal bookkeeping — is untouched.

Enable it with:

```bash
./autodesk_fusion_installer_x86-64.sh install --runtime wine-fix --no-dimmer
```

The choice is stored in the manifest (`system.dimmer`), so a later `install` that does not repeat the flag keeps it — the launcher is regenerated whenever its version changes, and without that record the overlay would silently come back.
`--dimmer` clears the record and writes a launcher without `AFI_NO_DIMMER`.
The launcher then exports `AFI_NO_DIMMER=1`, and `doctor` reports whether the runtime actually carries the patch.
Risks, in order of importance:

- **it keys off the measured alpha 76**, so a future Fusion build that dims with a different value simply keeps the overlay (no breakage, no effect);
- any *other* owned layered window that Wine is asked to paint with exactly that alpha would be hidden as well;
- the dimming effect itself is gone, which is the point, but the dialog then has no visual separation from the window behind it;
- Proton builds do not carry the bundled patches, so `--no-dimmer` only works with `--runtime wine-fix`.

### Data Panel and Notification Area on Wine

Fusion's **Data Panel** and the **Notification Area** are QtWebEngine views that render through ANGLE -> D3D11.
Proton ships DXVK; stock Wine falls back to its builtin D3D11, which ends up in the GL/EGL path, so the panels stay empty boxes: a renderer spins at ~190 % CPU while painting nothing and Fusion logs `libEGL warning: egl: failed to create dri2 screen`.
The FremontJs data layer is not involved - its bundled Node.js server runs fine either way.

`--runtime wine` and `--runtime wine-fix` therefore install **DXVK** into the prefix in a dedicated `dxvk` step, independent of the driver chosen for the canvas (`--gpu` only decides that).
The step is skipped once the marker `<prefix>/.afi-dxvk-installed` exists, and Proton needs nothing because its runtime already contains DXVK.

Environment variables are not a workaround:

- `QTWEBENGINE_CHROMIUM_FLAGS` never reaches the renderer - Fusion substitutes its own flag list (`--no-sandbox` is present, `--disable-gpu` is not);
- `LIBGL_ALWAYS_SOFTWARE=1` stops the spin but makes Fusion page-fault, because it explicitly asks for a hardware device (`libEGL warning: Not allowed to force software rendering when API explicitly selects a hardware device`).

### Diagnosing a failed launch

When Fusion exits non-zero, the launcher runs `$INSTALL_DIR/bin/autodesk_fusion_diagnostics.sh`, prints the exit code (5 is reported as `STATUS_ACCESS_VIOLATION`) and writes `$INSTALL_DIR/logs/last-launch.log` with the resolved `Fusion360.exe`, the newest `AppLogFile*.log`, any Fusion crash marker and the `err:`/`page fault` lines of `~/steam-*.log` when `PROTON_LOG=1` was used.
Only files written after the launch started are included; when no AppLog appeared at all, the bundle says so — that usually means another instance was already running, or Fusion failed before it could log.

The launcher is single-instance: it takes a `flock` on `$INSTALL_DIR/logs/launcher.lock` and exits with code **6** plus a message instead of starting a second Fusion while one is active in the prefix.
Starting a second instance next to a hung one makes Fusion show its Service Utility and exit 5, which looks exactly like a crash.

If Fusion stops at “Initializing - Autodesk Fusion” and the diagnostics bundle reports “no Identity Services activity”, the Autodesk Identity Manager was never started.
The launcher can pre-start it (opt-in, currently an experiment):

```bash
AFI_START_IDENTITY=1 ~/.autodesk_fusion/bin/autodesk_fusion_launcher.sh
```

That starts `AdskIdentityManager.exe` through the runtime in the background, waits five seconds and then launches Fusion, logging to `logs/identity-manager.log`.
`last-launch.log` records the `Identity Services/Log/IdServices.log` tail, or states that there was none.
After a completed streamer repair Fusion reaches sign-in on its own, so the flag is a diagnostic rather than a requirement.

### One installation at a time

Running two installations simultaneously (for example the `proton` and the `wine-fix` one) is not supported: Fusion notices the other session and asks to suspend it, because both share host-level state.
Close one before starting the other.
The launcher's own guard only covers *its* installation.
Registering several installations is fine, and `--set-default` decides which one receives the `adskidmgr` sign-in callbacks.

### Uninstall records and leftovers

The manifest is archived under `$XDG_STATE_HOME/autodesk-fusion/uninstalled/<installId>.manifest` before the installation directory is deleted, and the archived copy is never pruned.
When a manifest is deleted while actions are still unapplied — `--purge`, or `clean --logs`/`--all` — a warning lists them and points at the archive, and the archive records them itself as `pending.N=…` entries, so the remaining work stays documented:

```
$ uninstall --all --purge            # no --remove-packages, no --remove-system-changes
[WARN] 3 recorded action(s) were not undone:
[WARN]   - remove packages (apt): libssl-dev …
[WARN]   - remove the umu runtime /home/user/.local/share/umu
[WARN] They stay recorded in ~/.local/state/autodesk-fusion/uninstalled/….manifest
```

Two related behaviours worth knowing:

- Removal only knows what a manifest recorded.
  A directory created by an **older installer version** (for example `~/.local/share/umu` from a Proton run before `umuRuntimePath`/`removeUmuRuntime` existed) has no undo entry, so `--remove-system-changes` leaves it in place — delete it by hand after confirming nothing else uses umu.
- After the desktop entries are gone, a kept `x-scheme-handler/adskidmgr` handler would point at a deleted file.
  That case is repaired unconditionally: the scheme is reassigned to a surviving installation's handler, or the entry is dropped when none is left.

### Work directory and artifacts

The work root defaults to `$PWD`; `--work-dir` overrides it.
If the work root is `$HOME`, the installer warns and asks for confirmation.
`/` is rejected and the nearest existing parent must be writable.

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

`downloads/` is the cache, including `<file>.meta` sidecars with source URL, SHA-256, size and download timestamp.
`reports/` contains full summary reports for install, uninstall and build runs.
`manifests/` contains work copies of installation manifests.

The default installation directory is `$HOME/.autodesk_fusion`; registry and logs for installations live there or in `$XDG_STATE_HOME/autodesk-fusion`.

### State, resume and reports

- Registry: `$XDG_STATE_HOME/autodesk-fusion/registry`
- State/journal: `$XDG_STATE_HOME/autodesk-fusion/`
- Install manifest: `$INSTALL_DIR/.installer/manifest`
- Work manifest copy: `$WORK_DIR/manifests/<installId>.manifest`
- Reports: `$WORK_DIR/reports/<timestamp>-<command>.txt`

Install steps are recorded in the manifest and skipped on a subsequent run when they are already complete.
Re-running `install` against the same directory and runtime resumes the same installation ID.
A different runtime creates a new ID.

Every install, uninstall and build run prints a summary on exit, including partial or failed runs.
It lists changed files, installed/removed packages, system changes, artifacts and the next relevant paths.
`clean` prints a summary but does not write a new report into the directory it just cleaned.
A manifest is deleted only when its record survives elsewhere (the installation directory or `$XDG_STATE_HOME/autodesk-fusion/uninstalled/`); otherwise `clean` warns first, so `pending.N=` entries are not lost unnoticed.

### Downloads, checksums and pinning

Artifact URLs are mostly rolling.
`downloadFetch` supports an optional expected SHA-256 argument; the artefacts whose path or content is critical pass one (the Prebuilt Wine runner, the Identity Manager package and the Wine Gecko addon), the rest do not.
The actual hash of every downloaded file is recorded in its `.meta` sidecar either way.

Without a pinned hash, completeness is validated against the server: `curl --head` reports the final `Content-Length`, and a cached file whose size differs is downloaded again instead of being reused.
The same comparison runs directly after a download, so a truncated transfer fails immediately rather than in a later step.
Servers that do not report a size (chunked responses, rejected `HEAD`) are skipped, and `--offline` never queries the server.

The files consumed by every wine/Proton installation (`winetricks`, `FusionClientInstaller.exe`, `MicrosoftEdgeWebView2RuntimeInstallerX64.exe`, `siappdll.dll`, `autodesk_fusion.svg`) are listed in `afiRequiredDownloads` in `lib/60_download.sh`.
The `downloads` step uses `downloadCheck`, so a resumed run re-runs it when one of them is missing or truncated — for example after `clean` or when the work directory was wiped.
The `winetricks` and `client` steps call `downloadVerify` first and fail within seconds instead of after a long prefix setup.
The Fusion installer alone is about 1.6 GB and the WebView2 runtime about 294 MB, so a partially populated cache is easy to spot this way.

To pin a file, add the expected hash as the fourth argument to its `downloadFetch` call in `lib/60_download.sh`, for example:

```bash
downloadFetch "FusionClientInstaller.exe" "$afiFusionInstallerUrl" \
    "$afiDownloadDir" "0123456789abcdef..."
```

A future CLI option may expose checksum pinning directly (see [Future plans](#future-plans)).

### Recovering from a broken installation

Prefer the narrowest action when something is wrong:

| Problem | Action |
|---------|--------|
| A download is missing or truncated | re-run `install`; the `downloads` step re-runs by itself. Delete a single file to re-fetch only that one |
| Everything should be fetched again | `--refresh`, or `clean --cache` |
| Prefix is broken or half-configured (e.g. a failed .NET install) | `install --reinstall-prefix`; downloads, runtimes and umu data are kept |
| Fusion stops at “Loading additional modules” | re-run `install`; the `client` step verifies `FusionLauncher.exe.ini` and repairs |
| Free space or a forced Wine/Proton rebuild | `clean --artifacts` |
| Work logs/reports should be reset | `clean --logs` |

Avoid `clean --all` while diagnosing an install: it deletes `fusion-proton-build/` (the patched Proton archive and the recorded SteamRT image) and the work copies of the manifests, none of which is needed to recover from a download or prefix problem.

### Removing a legacy installation

This guide is for installations created by the old upstream 2.1.5 setup script on Ubuntu 22.04 or 24.04.
The old script is not included in this repository; it can be redownloaded from the upstream Codeberg project if you prefer its `--uninstall` command.
Otherwise follow the manual steps below.

#### 1. Inventory the old installation

```bash
ls -la ~/.local/share/applications/wine/Programs/Autodesk
cat ~/.local/share/applications/wine/Programs/Autodesk/installs.log
for d in ~/.local/share/applications/wine/Programs/Autodesk/*/; do
    echo "== $d"; cat "$d/location.log" 2>/dev/null
done
ls -d ~/.autodesk* ~/fusion-* 2>/dev/null
ls -la ~/.steam/root/compatibilitytools.d 2>/dev/null
```

The old default installation directory was `~/.autodesk_fusion`; custom paths may appear in `location.log`.

#### 2. Remove Fusion installations, prefixes and desktop entries

```bash
rm -rf "$HOME/.autodesk_fusion"          # or the path from location.log
rm -rf ~/.local/share/applications/wine/Programs/Autodesk
rm -f ~/.local/share/applications/adskidmgr-opener.desktop
rm -f ~/.local/share/applications/wine-extension-*.desktop
rm -f ~/.local/share/applications/wine-protocol-fusion360.desktop
update-desktop-database ~/.local/share/applications 2>/dev/null || true
```

The old installer also registered `x-scheme-handler/adskidmgr`.
If it is still set, restore your preferred handler:

```bash
xdg-mime query default x-scheme-handler/adskidmgr
xdg-mime default <your-handler>.desktop x-scheme-handler/adskidmgr
```

Removing the handler files alone may leave a stale entry in `~/.config/mimeapps.list`; remove that line manually if necessary.

#### 3. Remove old Wine/Proton artifacts

```bash
rm -rf ~/fusion-wine-build ~/fusion-wine-source
rm -rf ~/fusion-proton-build ~/fusion-proton-source
rm -rf ~/.steam/root/compatibilitytools.d/GE-Proton11-Fusion
rm -f /tmp/wine-captionless-popups.patch
```

Only remove a `compatibilitytools.d` entry if the old installer created it.

#### 4. Revert apt source changes manually

The old installer modified apt configuration.
Do not use automated `sed` commands here; inspect each file, change only the relevant line, save and exit.

##### Ubuntu 22.04: `/etc/apt/sources.list`

```bash
sudoedit /etc/apt/sources.list
```

The old installer uncommented `deb-src` entries for the Wine build dependencies.
Search for `deb-src`.
For each line that was originally commented out, put a `#` back at the beginning, for example:

```text
# deb-src http://archive.ubuntu.com/ubuntu jammy main restricted
```

Save and exit the editor.
If you are unsure whether a line was changed by the installer, compare it with a fresh Ubuntu 22.04 `sources.list` or with your distribution's defaults.

##### Ubuntu 24.04: `/etc/apt/sources.list.d/ubuntu.sources`

```bash
sudoedit /etc/apt/sources.list.d/ubuntu.sources
```

Find entries that look like `Types: deb deb-src` and change them back to `Types: deb`.
Save and exit.
If your system still uses `/etc/apt/sources.list`, use the 22.04 instructions instead.

##### Remove WineHQ and Mozilla repository files

```bash
sudo rm -f /etc/apt/sources.list.d/winehq-*.sources
sudo rm -f /etc/apt/keyrings/winehq-archive.key
sudo rm -f /etc/apt/sources.list.d/mozilla.list
sudo rm -f /etc/apt/keyrings/packages.mozilla.org.asc
sudo rm -f /etc/apt/preferences.d/mozilla
sudo apt update
```

Remove the Mozilla files only if the old installer replaced Snap Firefox with the DEB build.

#### 5. Remove packages installed by the old installer (optional)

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
Remove only packages you can identify as installed by the old installer, and do not blindly remove `build-essential` or graphics libraries.

#### 6. Revert architecture, services and desktop settings

```bash
# Only if no i386 packages remain installed.
dpkg --print-foreign-architectures
sudo dpkg --remove-architecture i386

sudo systemctl disable --now spacenavd
gsettings reset org.gnome.mutter check-alive-timeout
```

The desktop entries and the MIME handler are already covered by step 2.
`dpkg --remove-architecture i386` fails while i386 packages are installed; that is expected.

#### 7. What cannot be reverted with certainty

- The old installer did not keep backups of apt source files.
  Lines it changed may have been overwritten by later updates or manual edits.
- It deleted some existing Wine apt source entries and purged Wine packages without a backup (`rm /etc/apt/sources.list.d/wine*`, `apt remove wine* --purge`).
- Older package versions may no longer be available in the repositories.
- Removing or replacing Snap Firefox changed package state and may have left Snap user data behind.
- Older flows deleted apt keys with `apt-key del`; those keys cannot always be restored automatically.
- The old installer's `sed` changes were not recorded.
- Any changes made after the installation are outside its control.

#### 8. Verify the cleanup

```bash
dpkg -l | grep -E 'wine|spacenavd' || true
apt-cache policy winehq-staging
ls -la /etc/apt/sources.list.d/
grep -R 'deb-src' /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null || true
systemctl status spacenavd --no-pager 2>/dev/null || true
gsettings get org.gnome.mutter check-alive-timeout
xdg-mime query default x-scheme-handler/adskidmgr
```

## Future plans

- [ ] Checksum pinning through a CLI option.
  - [ ] Offline/mirror mode.
    (`--offline` alone exists)
- [ ] Tested support for more apt-based distributions, such as Debian and Linux Mint.
- [ ] Localization; the current installer is English-only.
- [ ] CI.
  - [x] A fuller automated test suite (`tests/smoke.sh`, 55 cases).
- [ ] Containerized workflows.
  - [x] `build proton` runs inside the SteamRT container.
  - [ ] Install workflows.
- [ ] Snapshot-based rollback.
  - [x] Multi-install and default selection (`--dir`, `--set-default`, manifest-driven uninstall).
- [ ] A graphical front-end on top of the manifest/state layer.

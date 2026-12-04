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
| Ubuntu derivatives (`ID_LIKE=ubuntu`, Mint, Pop!_OS, Zorin, elementary) | Not officially supported |
| Other apt-based systems | Not officially supported |
| Non-apt systems | Aborts before making changes |

The installer is x86_64-only.

### Requirements

- `sudo` access for apt, WineHQ/Mozilla repository setup and system changes
- at least 10 GB free space in the installation filesystem
- more space for Wine/Proton source trees and builds
- a graphical session for running Fusion
- for `--runtime proton`: Python 3.12+ (system or the pinned pyenv fallback) and
  network access plus roughly 2–3 GB of free space for the umu-launcher Steam
  Runtime, which is downloaded on first use
- for `--runtime proton`: the i386 architecture and 32-bit Mesa GL packages,
  installed automatically by the umu package group

#### Wayland sessions

Fusion runs on a Wayland desktop through **XWayland**. The patched Wine runtime
is built with the X11 driver only (`winex11.drv`); Wine's experimental Wayland
driver is not built and Fusion is not supported on it. On a Wayland session
XWayland provides `DISPLAY` (typically `:1` under mutter), so the installer and
the launcher need no extra configuration — but XWayland has to be running:
`echo "$DISPLAY"` must print something like `:1`, otherwise the prefix and
Identity Manager steps have no display and fail. The offscreen-swap fix in the
patched runtime applies to this path as well, since XWayland is still X11.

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
| `--idm-installer FILE` | Install this Identity Manager package (tar.xz or .exe) instead of downloading it |
| `--dir DIR` | Installation directory; default `$HOME/.autodesk_fusion` |
| `--extensions LIST` | `all` or a comma-separated list of extension identifiers |
| `--gpu GPU` | `auto` (default), `nvidia`, `amd` or `intel` |
| `--firefox MODE` | `keep` (default) or `deb` |
| `--steam-dir DIR` | Explicit Steam installation directory |
| `--install-to-steam` | Copy the Proton runtime into a real Steam `compatibilitytools.d` |
| `--reuse-prefix` | Reuse an existing prefix (default) |
| `--reinstall-prefix` | Recreate the prefix from scratch |
| `--with-spacenavd` | Install and enable optional 3Dconnexion SpaceMouse support |
| `--no-dimmer` | Hide the black overlay Fusion draws behind its modal dialogs (needs `--runtime wine-fix`) |
| `--set-default` | Make this installation the default `adskidmgr` MIME handler |

Runtime behaviour:

- `wine` uses the system Wine. If it is missing or older than 11.1, the
  installer offers to add the recorded WineHQ repository and install
  `winehq-staging`.
- `wine-fix` uses the patched Wine runtime in `$WORK_DIR/fusion-wine-build`.
  The runtime also stages `wine-gecko-2.47.4-x86_64.msi` in its
  `share/wine/gecko/` directory (pinned URL and SHA-256, ~51 MB): Wine installs the
  addon from there instead of interrupting the client installation with a
  "Gecko is not installed" dialog, and Fusion's streamer needs it — without Gecko
  its HTML view crashed in `nujsbridgepythonextension10.pyd` and left a
  `backtrace.txt` in the prefix. Only the 64-bit addon is staged, which is all
  Fusion uses; 32-bit applications would still be asked. System `wine` and
  Proton are not touched.
  `--runtime-source=build` compiles it locally, `prebuilt` downloads a prepared
  archive, `auto` (default) picks whichever works here: the prebuilt archive is
  linked against **glibc 2.38** (Ubuntu 24.04 and newer), so on older systems
  `auto` builds instead of downloading, and an explicit `prebuilt` fails with a
  hint rather than a linker error. The archive is pinned to release `Version_3`
  and verified by SHA-256.
- `proton` uses `$RUNTIME_DIR/<version>` (default
  `$INSTALL_DIR/runtime/<version>`). If it is absent, a prebuilt archive or a
  local build can be used. Proton runs through **umu-launcher**, which provides
  the Steam Runtime container, so a real Steam installation is not required and
  the host glibc does not have to match the SteamRT 4 build (important on Ubuntu
  22.04). The pinned umu zipapp is installed in `$INSTALL_DIR/umu`; the matching
  Steam Runtime is downloaded to `$XDG_DATA_HOME/umu` on first use.
- `--install-to-steam` only copies into an existing real
  `compatibilitytools.d`. The installer never creates a fake Steam directory.

#### Proton, umu-launcher and Python

GE-Proton is built in the SteamRT 4 SDK and its binaries require the matching
Steam Runtime (glibc 2.38+ on current builds). Running the Proton binary directly
fails on older hosts such as Ubuntu 22.04 with
`version 'GLIBC_2.38' not found`. The installer therefore runs Proton through
**umu-launcher 1.4.4**, the upstream-supported way to use GE-Proton outside
Steam:

- the pinned umu zipapp is downloaded once and installed in
  `$INSTALL_DIR/umu/umu-run`;
- `$INSTALL_DIR/bin/autodesk_fusion_umu.sh` sets the umu environment
  (`WINEPREFIX`, `PROTONPATH`, `GAMEID`) and executes the zipapp;
- `$INSTALL_DIR/bin/autodesk_fusion_proton.sh` accepts the Proton CLI shape
  (`run <exe> ...`) used by the generated launchers and forwards to umu;
- the first Proton run downloads the Steam Runtime required by this Proton build
  into `${XDG_DATA_HOME:-$HOME/.local/share}/umu` (roughly 2–3 GB).

The host interpreter for umu is resolved separately: the system `python3` is
used when it is at least 3.12; otherwise the pinned CPython 3.12.16 is compiled
with `pyenv` (which must be installed and in `PATH`, with `$PYENV_ROOT/bin` and
`~/.pyenv/bin` also probed). Its apt build dependencies are a separate, confirmed
package group. The interpreter is exposed through `python3`/`python` shims in
`$INSTALL_DIR/bin`, and the umu wrapper uses the shim. The manifest records
`pythonVersion`, `pythonInterpreter`, `pythonManaged`, `umuVersion` and
`umuRuntimePath`; `status` and `doctor` report them.

A Python version provisioned by the installer is recorded as an artifact and as
an undo entry. `uninstall --remove-system-changes` removes it only when this
installer created it and no other registered installation uses it; the same
switch removes the umu runtime if this installer created it and it is not shared
with another registered installation. The umu data directory is shared by
umu-launcher, so the installer cannot see non-installer umu users; remove it
manually if other applications rely on it. `--offline` cannot download the umu
zipapp or the Steam Runtime when they are missing; `python-build` output is
written to `$WORK_DIR/logs/python-build.log`.

The first Proton run asks before downloading the Steam Runtime (unless `--yes`
is given). umu selects the container from the Proton build's
`toolmanifest.vdf`: the installer reads `require_tool_appid` and maps it to the
runtime variant (`4183110` → `steamrt4`). A build without that field would be
executed on the host loader instead — the glibc failure — so the install step
fails with an explanation instead of silently running broken. The variant is
recorded as `umuRuntimeAppid`/`umuRuntimeVariant`, reported by `status`, and
checked by `doctor` together with `mtree.txt.gz` in
`$XDG_DATA_HOME/umu/<variant>`. `doctor` also warns when unprivileged user
namespaces are disabled, because the container cannot start without them.

`--gpu` mapping: `nvidia` and `amd` select DXVK, `intel` selects OpenGL, and
`auto` inspects the PCI devices reported by `lspci` (falling back to OpenGL). In
`auto` mode a **dedicated GPU is preferred over an integrated one** — NVIDIA,
then AMD, then Intel — because a hybrid laptop lists its iGPU first and taking
the first match would pick that. The summary reports the decision, for example
`GPU driver selection: DXVK (NVIDIA)`; use `--gpu` to override it.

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

#### Windows components and dialogs

The prefix is configured with `winetricks` in groups, each with its own log and a
40-minute timeout (`afiWineToolsTimeoutSec`):

| Group | Log | Verbs |
|-------|-----|-------|
| sandbox | `logs/winetricks_sandbox.log` | `sandbox` |
| .NET | `logs/winetricks_dotnet.log` | `dotnet20 dotnet48` |
| components | `logs/winetricks_components.log` | `atmlib gdiplus corefonts cjkfonts msxml4 msxml6 vcrun2022 fontsmooth=rgb winhttp win10` |
| follow-ups | `logs/winetricks_cjkfonts_2.log`, `logs/winetricks_win11.log` | `cjkfonts`, `win11` |

`dotnet20` is installed before `dotnet48` because the .NET 4.x installers need it
(wine bug 41727). The Microsoft installers inside the prefix can still open their
own windows, and some of them wait for a click. A group that hits the timeout, or
that fails, aborts the step with a message naming the log; dismissing the dialog
and re-running `install` resumes at the same step. `logs/winetricks_dotnet.log`
is the file to look at when a `.NET Framework 4.0` dialog appears.

The `sandbox` verb runs winetricks' `isolate_home`, which replaces every symlink
below `drive_c/users/<user>` that points into `$HOME` with a real, empty
directory. The `Downloads` entry in the prefix is such a symlink, so the
installer creates it **after** the winetricks groups, immediately before the
WebView2, client and extension steps (each of those steps also re-asserts it).
That way `C:\users\steamuser\Downloads` resolves to `$WORK_DIR/downloads`. A
real `Downloads` directory that winetricks left behind is moved aside as
`Downloads.afi-backup-<timestamp>` rather than deleted.

#### Registry overrides and Fusion startup

A separate `overrides` step applies the Wine DLL overrides and the X11 driver
settings, and records `system.overrides=applied` in the manifest. It runs after
`winetricks` and before the client installation, and its check re-runs it when
the overrides are missing.

The installer deliberately does **not** set the `bcp47langs` override. Upstream
used `bcp47langs=""` as a Wine < 11 workaround, but an empty override *disables*
the DLL, and Wine 11 implements `bcp47langs`. With it disabled, Fusion's
language/region lookup returns null while the "Application Ready" task runs,
which crashes `NsTypes10.dll` with `0xC0000005` — the launcher then exits with
code **5** and Fusion shows its Service Utility. On a resumed `install` the
override step deletes a leftover `bcp47langs` key, so existing prefixes are
repaired automatically; `doctor` also reports it. To fix a prefix by hand:

```bash
~/.autodesk_fusion/bin/autodesk_fusion_umu.sh \
    reg delete "HKCU\Software\Wine\DllOverrides" /v bcp47langs /f
```

The same step disables Wine's own desktop integration. `winemenubuilder.exe`
turns Windows URL-protocol and file-type registrations into `.desktop` files, and
for Fusion that produces a **second launcher** that is easy to mistake for ours:

```
[Desktop Entry]
Name=NLauncher Application
MimeType=x-scheme-handler/fusion360;
Exec=env "WINEPREFIX=…/wineprefixes/default" wine start %u
```

It is the *exe's* version name, `wine start %u` cannot start Fusion through our
launcher, and it appears next to the `Autodesk Fusion (<install id>)` entry the
installer writes. The override is therefore set to an empty value (which
*disables* the DLL, the same mechanism that made `bcp47langs` crash), and the
`overrides` step removes what earlier sessions produced:

- `~/.local/share/applications/wine-protocol-fusion360.desktop`
- `wine-extension-{cam360,f2d,f2t,f3d,f3z,fbrd,flbr,fsch}.desktop`
- the `wine/Programs/Autodesk` menu entry with its `.directory` and the merged
  `~/.config/menus/applications-merged/wine-Programs-Autodesk-Autodesk Fusion.menu`

Handlers for other file types (`wine-extension-pdf.desktop` and friends) are left
alone. Installations created before this change re-run the step once, because
`installOverridesCheck` requires the `system.menu-integration=winemenubuilder
disabled` marker; a plain `install` therefore cleans an existing desktop up. To
remove a stale file by hand:

```bash
rm -f ~/.local/share/applications/wine-protocol-fusion360.desktop
```

When Fusion exits non-zero, the launcher runs
`$INSTALL_DIR/bin/autodesk_fusion_diagnostics.sh`, prints the exit code (5 is
reported as `STATUS_ACCESS_VIOLATION`) and writes
`$INSTALL_DIR/logs/last-launch.log` with the resolved `Fusion360.exe`, the newest
`AppLogFile*.log`, any Fusion crash marker and the `err:`/`page fault` lines of
`~/steam-*.log` when `PROTON_LOG=1` was used. Only files written after the launch
started are included; when no AppLog appeared at all, the bundle says so — that
usually means another instance was already running, or Fusion failed before it
could log.

The launcher is also single-instance: it takes a `flock` on
`$INSTALL_DIR/logs/launcher.lock` and exits with code **6** plus a message
instead of starting a second Fusion while one is active in the prefix. Starting a
second instance next to a hung one makes Fusion show its Service Utility and exit
5, which looks exactly like a crash.

If Fusion stops at “Initializing - Autodesk Fusion” and the diagnostics bundle
reports “no Identity Services activity”, the Autodesk Identity Manager was never
started. The launcher can pre-start it (opt-in, currently an experiment):

```bash
AFI_START_IDENTITY=1 ~/.autodesk_fusion/bin/autodesk_fusion_launcher.sh
```

That starts `AdskIdentityManager.exe` through the runtime in the background,
waits five seconds and then launches Fusion, logging to
`logs/identity-manager.log`. `last-launch.log` records the
`Identity Services/Log/IdServices.log` tail, or states that there was none. After
a completed streamer repair Fusion reaches sign-in on its own, so the flag is a
diagnostic rather than a requirement.

#### Client installation and the webdeploy streamer

`FusionClientInstaller.exe` is a self-extracting bootstrap for Autodesk's
webdeploy streamer (`streamer.exe`). The streamer installs or repairs the
production tree and writes `FusionLauncher.exe.ini`; only then is Fusion
launchable. A silent pass (`--quiet`) can finish while the streamer is still
incomplete: the ini stays the 154-byte “place-holder” text, the production tree
is missing components and Fusion stops at “Loading additional modules”.

The client step therefore verifies the launcher configuration after the two
silent passes and, when it is still missing, runs the installer once
**without `--quiet`** — the “Autodesk Application Installer” window — and waits
for the ini to appear. That pass is stopped as soon as the ini is configured: it
can otherwise end in `VersionExists: No need to update` and then leave its window
open, idling until the timeout (observed on a Wayland installation, where the
tree was complete after 12 minutes but the step kept waiting). If the ini never
appears, the step fails and points at `logs/FusionClientInstaller_3.log` and the
streamer log inside the prefix. A repair can take 15 minutes or more. The step's check re-runs it on a later
`install` when the ini is still a placeholder or `Fusion360.exe` is missing, so
an existing, silently broken installation is repaired without `--clean` or a new
prefix.

The generated launcher prefers `FusionLauncher.exe` when its ini is configured
and falls back to `Fusion360.exe` otherwise.

Stopping that pass by its wine wrapper is not enough: the Windows-side
`streamer.exe` keeps running and holds an “Autodesk Application Installer”
window (866×539, parented to a gnome-shell proxy window) that cannot be closed
and survives the whole installation. The client step therefore ends with
`installStopInstallerLeftovers`, which stops `streamer.exe`,
`FusionClientInstaller.exe` and `ADPClientService.exe` **scoped to this prefix**
(`WINEPREFIX` in `/proc/<pid>/environ`), so a second installation or a running
Fusion is never touched. `installRun` calls it once more at the very end to also
cover a resumed run whose earlier attempt was interrupted.

#### Sign-in needs the vendor Identity Manager

A browser sign-in only completes with the **Identity Manager installed as a
separate package** in the prefix. Fusion ships its own copy of the Identity
Manager (`webdeploy/production/<hash>/Autodesk Identity Manager`), but that copy
ships `AdskIdentityManager.config` with

```
"quitOnIdle": true
"quitOnIdleDelay": "P0Y0M0DT0H0M1S"     <- one second
```

so the SSO server exits about a second after its last client disconnects. The
browser login takes longer than that, so the callback arrives when no server is
listening and the code is dropped:

```
Custom URI: Found valid http route: /login
Send oauth2 code skipped. No SSO server is running.
```

The vendor package (`Identity Manager <version> English-US 64-Bit (Windows)`,
the build the installer provisions is **1.19.2**, the same one Windows uses)
installs to
`C:\Program Files\Autodesk\AdskIdentityManager\<version>` with
`quitOnIdleDelay = P0Y0M0DT0H5M0S` (five minutes) and registers
`HKLM\SOFTWARE\Autodesk\AdskIdentityManager`. `AdskIdentitySDK` prefers that
path, so Fusion uses the vendor copy — exactly as it does on Windows:

```
Getting latest AdskIdentityManager path from registry: C:\Program Files\Autodesk\AdskIdentityManager\1.19.2.0
Found SSO server app at .../1.19.2.0/AdskIdentityManager.exe
```

`install --runtime proton` provisions it automatically: the payload is fetched
from Autodesk's public fulfilment CDN and installed unattended. The path is
pinned by the component's UPI2, carries no account or token and is verified by
SHA-256, exactly like the other pinned artefacts:

```
https://dds.autodesk.com/NetSWDLD/ODIS/prd/1.0/IDSDK/DA0DAFFC-6DE7-399A-9FC9-0D1456C9D809/pkg.identity_manager.tar.xz
```

The archive holds a single file (`x64/AdskIdentityManager/AdskIdentityManager-Installer.exe`),
which the installer runs with `--mode unattended`. It stages that binary inside
`drive_c/temp` and starts it from there: the InstallBuilder payload crashes when
Wine cannot map the caller's working directory (`could not open working
directory`), which is the case for a run started from a host directory. This needs a display, so run
the installation from your desktop session. To use a package you already have
(Autodesk Account → Product Updates → *Identity Manager*, 220 MB) pass
`--idm-installer FILE`; a `.exe` is used directly, a `tar.xz` is extracted first.

The step runs for every runtime (Proton through umu, otherwise plain Wine) and
is idempotent: it is skipped once
`Program Files/Autodesk/AdskIdentityManager/<version>/AdskIdentityManager.config`
exists, and it runs again after a `clean`-style reset or a new prefix.

Do **not** edit `AdskIdentityManager.config` by hand: it is signed, and any
change makes the identity manager log
`Verification failed … BCryptVerifySignature failed: 0xc000a000`.

##### The callback must reach the running container

Even with the vendor Identity Manager, the `adskidmgr://` callback has to reach
the container Fusion runs in. A second `umu` invocation cannot start while
Fusion's container is up — it hangs during container startup, whatever the
executable (reproducible with `cmd.exe`). The generated
`bin/autodesk_fusion_idm.sh` therefore looks up the container's D-Bus name with
`steam-runtime-launch-client --list` and runs the Identity Manager inside the
existing container:

```
steam-runtime-launch-client --bus-name=com.steampowered.App0 -- \
    <runtime>/proton runinprefix .../AdskIdentityManager.exe 'adskidmgr:/login?code=…'
```

The launcher exports `UMU_CONTAINER_NSENTER=1` so the container publishes that
bus name. A successful callback looks like this in `IdServices.log`:

```
Sending oauth2 code signal to all 1 SSO server processes
Custom uri query signal received from another process through AdOAuth2Code-<pid>
```

Everything after that is Fusion's own token exchange (`GetOAuth2AccessToken …
Succeeded, status = 1000`).

#### Window frames under Proton (expected)

Under the Proton runtime Fusion's window has a Windows-style frame instead of
the GNOME one, and the same applies to every Wine window in the prefix (a test
with `notepad.exe` behaves identically). This is Proton's design, not a
regression:

- the window asks the window manager for **no decorations**
  (`_MOTIF_WM_HINTS` → `decorations = 0`) and has no `_NET_FRAME_EXTENTS`,
  so GNOME leaves it alone and Wine draws the frame itself;
- Proton patches the “let the window manager decorate” path out of its X11
  driver. `strings files/lib/wine/x86_64-unix/winex11.so` still contains
  `Managed`, `UseTakeFocus`, `GrabFullscreen` and `ScreenDepth`, but **no**
  `Decorated` — so the `Decorated=Y` entry this installer writes is inert under
  Proton and only takes effect with plain Wine (`--runtime wine-fix`).

There is no supported switch for this: GNOME honours the hint, and rewriting
`_MOTIF_WM_HINTS` at runtime does not make mutter re-evaluate the window (it is
only read when the window is managed). Native borders therefore require the
`wine-fix` runtime, which uses stock Wine and respects `Decorated=Y` — or simply
accepting Proton's frames.

#### Selection rectangles, highlights and picking

Fusion's canvas is a child window, so Wine renders it offscreen and copies it into
the top-level window after each swap. In Wine's EGL path that copy happened right
after `eglSwapBuffers`, before the X server had applied the new frame, so the
copy showed the *previous* one. Fusion only redraws on input, which is why
selection rectangles lingered, sketch-plane picking felt offset and edge
highlights appeared one frame late (reported upstream as
[#723](https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux/issues/723),
related to #686).

The `wine-fix` runtime therefore carries the following bundled patches
(`resources/wine-patches/`, applied by `buildWine`):

| Patch | Effect |
|---|---|
| `wine-offscreen-swap-sync.patch` | completes an offscreen EGL swap before Wine copies it to the parent window — rectangles and picking are correct on the OpenGL canvas |
| `win32u-vulkan-wait-for-present.patch` | the same for the Vulkan/DXVK present path, which is what the canvas uses with `--gpu nvidia`/`--gpu amd` |
| `winex11-owned-toolwindow-not-fullscreen.patch` | an owned tool window that covers the monitor (Fusion dims its main window while a modal dialog is open) is no longer treated as fullscreen and raised above the dialog, which used to leave a black, unclosable rectangle |
| `winex11-raise-managed-windows.patch` | Fusion raises its modal dialog above the dimming overlay with `SWP_NOACTIVATE`; that pure z-order change never reached X, so the overlay stayed on top and the dialog was invisible (the black box on “New Design”) |
| `winex11-owned-tool-windows.patch` | owned tool windows become **managed** windows (and get the utility type), so the window manager can keep palettes and dialogs in order. This replaces `wine-captionless-popups.patch`, which made them override-redirect |
| `server-expose-keep-owned-above-owner.patch` | an expose no longer lifts an owner above its own owned windows, and a disabled owner (the main window while a modal dialog is open) is not lifted at all |
| `winex11-hide-dimmer-overlay.patch` | optional (`install --no-dimmer`): the translucent black overlay Fusion puts behind a modal dialog is given an empty bounding shape, so the dialog sits on the normal window instead of a black rectangle. See below for the risks |

The first is adapted from cryinkfly/Autodesk-Fusion-360-on-Linux#723, the others
come from the Lolig4 fork whose runner this installer also uses. That fork rear
the older `wine-captionless-popups.patch` by `winex11-owned-tool-windows.patch`,
so a source tree that still carries the old patch gets it reversed before the
bundled set is applied (see `patchRemoveObsoleteCaptionless`). Proton builds do
not carry these patches yet.

One gap remains, and it depends on the canvas driver:

| Canvas | `--gpu` | Selection rectangles / picking | Edge highlight |
|---|---|---|---|
| OpenGL (`VirtualDeviceGLCore`) | `intel` | correct | **not drawn** |
| DXVK (`VirtualDeviceDx11`) | `nvidia`, `amd` | one frame behind again | drawn, one frame late |

DXVK presents through its own Vulkan path, which the patch does not cover, so a
hybrid laptop that `--gpu auto` sends to DXVK gets the old lag back. If edge
highlighting matters to you, stay on the DXVK canvas (`--gpu nvidia`/`--gpu amd`);
if correct picking and selection matter more, use `--gpu intel`. The selection
display style (`Simple`) and anti-aliasing were both ruled out as causes.

#### Hiding the modal dimmer (`--no-dimmer`)

Behind “New Design” and “Open File” Fusion lays a full-size, translucent black
owned window (layered, `LWA_ALPHA`, alpha 76) that dims the main window. Under
Wine on a compositing desktop it stays opaque, so the dialog sits on a black
rectangle. Observed behaviour worth knowing before trying to fix it:

- the overlay is a separate top-level window, 1920×1126 in the test setup,
  `WM_TRANSIENT_FOR` the main window, with `_NET_WM_WINDOW_OPACITY` set to `0x0`
  — yet still black, because the value is written **before** mutter manages the
  window and mutter only reacts to later changes;
- unmapping the window at that point is a no-op (Wine maps it afterwards);
- Fusion re-applies a window region to the overlay while resizing, which puts a
  full shape back.

`winex11-hide-dimmer-overlay.patch` therefore recognises the overlay
(`AFI_NO_DIMMER` set, `LWA_ALPHA`, alpha 76) and gives it an **empty
`ShapeBounding` region**, re-applying it from `sync_window_region` and
`sync_empty_window_shape` so a later region update cannot undo it. The window
stays mapped and layered, so its Win32 state — and with it Fusion's modal
bookkeeping — is untouched.

Enable it with:

```bash
./autodesk_fusion_installer_x86-64.sh install --runtime wine-fix --no-dimmer
```

The launcher then exports `AFI_NO_DIMMER=1`, and `doctor` reports whether the
runtime actually carries the patch. Risks, in order of importance:

- **it keys off the measured alpha 76**, so a future Fusion build that dims with
  a different value simply keeps the overlay (no breakage, no effect);
- any *other* owned layered window that Wine is asked to paint with exactly that
  alpha would be hidden as well;
- the dimming effect itself is gone, which is the point, but the dialog then has
  no visual separation from the window behind it;
- Proton builds do not carry the bundled patches, so `--no-dimmer` only works
  with `--runtime wine-fix`.

#### QtWebEngine panels need DXVK on Wine

Fusion's **Data Panel** and the **Notification Area** are QtWebEngine views that
render through ANGLE -> D3D11. Proton ships DXVK; stock Wine falls back to its
builtin D3D11, which ends up in the GL/EGL path, so the panels stay empty boxes:
a renderer spins at ~190 % CPU while painting nothing and Fusion logs
`libEGL warning: egl: failed to create dri2 screen`. The FremontJs data layer is
not involved - its bundled Node.js server runs fine either way.

`--runtime wine` and `--runtime wine-fix` therefore install **DXVK** into the
prefix in a dedicated `dxvk` step, independent of the driver chosen for the
canvas (`--gpu` only decides that). The step is skipped once the marker
`<prefix>/.afi-dxvk-installed` exists, and Proton needs nothing because its
runtime already contains DXVK.

Environment variables are not a workaround:

- `QTWEBENGINE_CHROMIUM_FLAGS` never reaches the renderer - Fusion substitutes
  its own flag list (`--no-sandbox` is present, `--disable-gpu` is not);
- `LIBGL_ALWAYS_SOFTWARE=1` stops the spin but makes Fusion page-fault, because
  it explicitly asks for a hardware device
  (`libEGL warning: Not allowed to force software rendering when API explicitly selects a hardware device`).

#### Only one installation at a time

Running two installations simultaneously (for example the `proton` and the
`wine-fix` one) is not supported: Fusion notices the other session and asks to
suspend it, because both share host-level state. Close one before starting the
other. The launcher's own guard only covers *its* installation.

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
| `--remove-system-changes` | Apply recorded system-file, repository, service, gsettings and architecture undo actions; remove a Proton Python and the umu runtime provisioned by this installer |

Default behaviour removes the installation directory, recorded desktop entries,
the `adskidmgr` MIME handler it installed and the registry entry. Package removal,
system-file reversion and removal of an installer-provisioned pyenv Python or umu
runtime are opt-in. The manifest is archived under
`$XDG_STATE_HOME/autodesk-fusion/uninstalled/<installId>.manifest`.

The archived copy is never pruned. When a manifest is deleted while actions are
still unapplied — `--purge`, or `clean --logs`/`--all` — a warning lists them and
points at the archive, and the archive records them itself as `pending.N=…`
entries, so the remaining work stays documented:

```
$ uninstall --all --purge            # no --remove-packages, no --remove-system-changes
[WARN] 3 recorded action(s) were not undone:
[WARN]   - remove packages (apt): libssl-dev …
[WARN]   - remove the umu runtime /home/user/.local/share/umu
[WARN] They stay recorded in ~/.local/state/autodesk-fusion/uninstalled/….manifest
```

Two related behaviours worth knowing:

- Removal only knows what a manifest recorded. A directory created by an **older
  installer version** (for example `~/.local/share/umu` from a Proton run before
  `umuRuntimePath`/`removeUmuRuntime` existed) has no undo entry, so
  `--remove-system-changes` leaves it in place — delete it by hand after
  confirming nothing else uses umu.
- After the desktop entries are gone, a kept `x-scheme-handler/adskidmgr` handler
  would point at a deleted file. That case is repaired unconditionally: the
  scheme is reassigned to a surviving installation's handler, or the entry is
  dropped when none is left.

`--dry-run` prints the installation, prefix and undo actions without changing
anything.

### `build`

```bash
./autodesk_fusion_installer_x86-64.sh build wine [--jobs N] [--clean]
./autodesk_fusion_installer_x86-64.sh build proton [--jobs N] [--clean] [--remove-build-image]
```

### Dependency installation

The `dependencies` step only hands **missing** packages to `apt-get`: it checks
each package with `dpkg-query` first and drops what is already installed. When
nothing is missing the step prints `All <group> packages are already installed;
nothing to do.` and does not call `apt-get` at all — so no `sudo` password is
needed on a re-run or on a second installation on the same machine.

- `build wine` installs the Wine build dependencies after confirmation, clones
  the matching Wine source branch, applies the Fusion patch, compiles and
  installs into `$WORK_DIR/fusion-wine-build`.
- `build proton` builds GE-Proton with the Fusion window patch inside the SteamRT
  container, so **Docker is required**. Only Docker is supported (rootful or
  rootless); Podman and other Docker wrappers are rejected. The mode is detected
  via `docker info` and reported, `docker` is passed to
  `configure.sh --container-engine`, and the first run pulls the SteamRT SDK
  image (~9.5 GB). The result is `<version>.tar.gz` in
  `$WORK_DIR/fusion-proton-build`.
- `--clean` removes the previous build directory before rebuilding.
- Existing build outputs are reused when present and `--clean` is not used.
- `--remove-build-image` removes the one SteamRT image that this build used,
  after the build completed successfully. The reference is resolved from the
  generated `Makefile` (`configure.sh` bakes `STEAMRT_IMAGE` into it, otherwise
  `Makefile.in`'s default applies) and written with its image ID to
  `$WORK_DIR/fusion-proton-build/.steamrt-image`, so a later run removes exactly
  that version — even if the tag has moved since. Removal targets the image ID
  and falls back to the reference; nothing outside the
  `registry.gitlab.steamos.cloud/proton/steamrt` namespace is ever touched.
  It is opt-in because re-pulling costs ~9.5 GB of download. A failed or
  interrupted build never removes the image. When the image is kept it is
  recorded as an artifact (`docker-image:<ref>`) in the manifest, so a later
  cleanup has a record of it; a removed image or one that was never pulled
  leaves no entry. Valid for `build proton` and for
  `install --runtime proton --runtime-source build`.

There is no native Proton build path. It was prototyped and dropped: the host
would have to replicate the whole SteamRT toolchain (i686 cross-GCC for the
`dav1d`/`libsoup` i386 builds, MinGW C/C++ for `wine-mono`, `afdko`/fontTools for
the bundled Windows fonts and the Meson bundled with the source), which is not
worth the maintenance. The former `--build-mode` switch is gone; it is now
reported like any other unknown option.

### `status`, `doctor` and `clean`

```bash
./autodesk_fusion_installer_x86-64.sh status [--dir DIR] [--json]
./autodesk_fusion_installer_x86-64.sh doctor [--dir DIR]
./autodesk_fusion_installer_x86-64.sh clean [--artifacts|--cache|--logs|--all]
```

`status` shows the platform, work/install/runtime/state paths, the manifest state
and the registry. `--json` emits the same data as JSON.

`doctor` checks required commands, work-directory writability, manifest state,
prefix/runtime presence, the recorded Proton Python and its shim, the umu bundle
and wrappers, the Fusion client (`production/<hash>/Fusion360.exe`), the WebView2
runtime, the configured Fusion graphics driver, a leftover `bcp47langs` override,
and registry entries pointing to missing directories. It returns status 1 when
issues are found.

`clean` removes work-root data only; it does not touch installation directories:

| Scope | Removes |
|-------|---------|
| `--artifacts` | `fusion-wine-source`, `fusion-wine-build`, `fusion-proton-source`, `fusion-proton-build` |
| `--cache` | `downloads/` |
| `--logs` | `logs/`, `reports/`, `manifests/` |
| `--all` | all of the above (default) |

It never touches the installation itself: the prefix, Proton runtime, umu bundle
and installed Fusion in `$INSTALL_DIR`, the umu Steam Runtime in
`$XDG_DATA_HOME/umu` and the registry/journal in `$XDG_STATE_HOME/autodesk-fusion`
are kept. The authoritative manifest is `$INSTALL_DIR/.installer/manifest`, so
`clean --logs` does not break a later resume.

Manifests are only deleted at the very end of a run, after logs, reports and
artifacts, and never without checking first: a work copy is dropped silently only
while the record still exists elsewhere (the installation directory or
`$XDG_STATE_HOME/autodesk-fusion/uninstalled/`). Otherwise `clean` warns and lists
whatever the manifest still owes, so `pending.N=` entries are not lost unnoticed.

Prefer the narrowest action when something is wrong:

| Problem | Action |
|---------|--------|
| A download is missing or truncated | re-run `install`; the `downloads` step re-runs by itself. Delete a single file to re-fetch only that one |
| Everything should be fetched again | `--refresh`, or `clean --cache` |
| Prefix is broken or half-configured (e.g. a failed .NET install) | `install --reinstall-prefix`; downloads, runtimes and umu data are kept |
| Free space or a forced Wine/Proton rebuild | `clean --artifacts` |
| Work logs/reports should be reset | `clean --logs` |

Avoid `clean --all` while diagnosing an install: it deletes
`fusion-proton-build/` (the patched Proton archive and the recorded SteamRT
image) and the work copies of the manifests, none of which is needed to recover
from a download or prefix problem.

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

Without a pinned hash, completeness is validated against the server: `curl
--head` reports the final `Content-Length`, and a cached file whose size differs
is downloaded again instead of being reused. The same comparison runs directly
after a download, so a truncated transfer fails immediately rather than in a
later step. Servers that do not report a size (chunked responses, rejected
`HEAD`) are skipped, and `--offline` never queries the server.

The files consumed by every wine/Proton installation
(`winetricks`, `FusionClientInstaller.exe`,
`MicrosoftEdgeWebView2RuntimeInstallerX64.exe`, `siappdll.dll`,
`autodesk_fusion.svg`) are listed in `afiRequiredDownloads` in
`lib/60_download.sh`. The `downloads` step uses `downloadCheck`, so a resumed run
re-runs it when one of them is missing or truncated — for example after `clean`
or when the work directory was wiped. The `winetricks` and `client` steps call
`downloadVerify` first and fail within seconds instead of after a long prefix
setup. The Fusion installer alone is about 1.6 GB and the WebView2 runtime about
294 MB, so a partially populated cache is easy to spot this way.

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
documentation are not shipped in this repository.

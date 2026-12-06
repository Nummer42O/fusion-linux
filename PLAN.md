# Autodesk Fusion Installer — Phased Plan and Status

Status: **all planned phases completed** for the private rework.

The implementation follows the agreed scope:

- Ubuntu 22.04/24.04 only; apt-based systems warn, non-apt systems abort
- camelCase for script variables and functions, `function name {` syntax
- modules loaded by one central entrypoint
- `$PWD` as the default work root
- XDG state registry plus manifest copies
- no `wineprefixes.log` or `installs.log`
- English-only messages
- no legacy automatic adoption; the legacy removal path is a manual guide

## Completed phases

### Phase 0 — Bootstrap, UI, CLI and platform detection

- [x] Replace the monolithic script with a thin entrypoint and `lib/` modules
- [x] Add logging, prompts, `runCmd`, `asRoot`, progress helpers and the always-on summary trap
- [x] Add the command line interface: `install`, `uninstall`, `build`, `status`, `doctor`, `clean`
- [x] Add global options: work dir, yes, dry-run, verbose, quiet, JSON, color, log file, offline and refresh
- [x] Detect Ubuntu 22.04/24.04, warn on derivatives, abort on non-apt systems
- [x] Validate work/install/runtime/state paths and warn on `$HOME` as work root
- [x] Add `.gitignore` for work artifacts and the native Proton spike
- [x] Apply camelCase names and `function name {` syntax

Phase commits: `3a9cda4`, `698cf98`

### Phase 1 — State, registry, manifests, journal and steps

- [x] Add the XDG state directory, registry and run journal
- [x] Add atomic manifest and registry writes
- [x] Add `flock`-based run locking
- [x] Add manifest copies in the installation directory and work root
- [x] Add the step engine with `check` / `run` / `undo` functions and resumable steps
- [x] Add package-plan display and confirmation groups
- [x] Add file/package/system/artifact tracking to the summary and full reports
- [x] Add resume support that reuses an existing install ID when runtime matches
- [x] Add `status` registry and manifest output, including JSON

Phase commit: `e274b8d`

### Phase 2 — Apt dependency layer and system adapters

- [x] Add separate package prompts for runtime, WineHQ/Wine, build dependencies and optional spacenavd
- [x] Add Ubuntu 22.04/24.04 core package lists
- [x] Add WineHQ repository setup using recorded apt drop-ins and a keyring
- [x] Add `i386` architecture setup
- [x] Add Wine 11.1+ detection and WineHQ staging installation
- [x] Add optional `spacenavd` installation and service enablement
- [x] Add system file, package, repository, service, gsettings and MIME adapters
- [x] Record undo entries for every system change
- [x] Add Firefox DEB support behind `--firefox=deb`

Phase commit: `dce2376`

### Phase 3 — Atomic downloads and cache

- [x] Add atomic `.part` downloads with retry and resume support
- [x] Add optional SHA-256 verification
- [x] Add cache metadata sidecars with URL, hash, size and timestamp
- [x] Add cache reuse, `--offline`, `--refresh` and URL-change detection
- [x] Add standard artifact downloads
- [x] Add extension downloads for `all` and custom lists
- [x] Add GPU option downloads (`DXVK.reg`, `NMachineSpecificOptions.xml`)

Phase commit: `7278a85`

### Phase 4 — Build pipelines

- [x] Add Wine build dependency planning and installation
- [x] Add safe patch application and reverse-detection
- [x] Add patched Wine source cloning, configuration, compilation and installation
- [x] Add Proton container build support
- [x] Add Proton source preparation, patching, configuration and redistribution archive
- [x] Add build reuse and `--clean` handling
- [x] Add the gitignored native Proton spike script and placeholder
- [x] Add build artifact reporting

Phase commit: `2983d2d`

### Phase 5 — Installation pipeline

- [x] Add runtime resolution for system Wine, patched Wine and Proton
- [x] Add prebuilt runtime download and local build paths
- [x] Add standalone Proton support without requiring Steam
- [x] Add optional Steam `compatibilitytools.d` installation
- [x] Add prefix creation/reuse and Wine/Proton initialisation
- [x] Add winetricks setup, Windows components, WebView2, DXVK and registry overrides
- [x] Add Fusion client installation and client logs
- [x] Add DLL path fixes and `siappdll.dll` patching
- [x] Add GPU option copying
- [x] Add selected extension installation
- [x] Add generated runtime-aware launcher and identity-manager helper
- [x] Add desktop entries and MIME handler registration
- [x] Add install resume and final manifest state

Phase commit: `70a74b1`

### Phase 6 — Uninstall, doctor and clean

- [x] Add manifest-driven uninstall
- [x] Add undo replay in recorded order
- [x] Add `--all`, `--keep-prefix`, `--purge`, `--remove-packages` and `--remove-system-changes`
- [x] Add desktop/MIME cleanup
- [x] Add registry removal and manifest archiving
- [x] Add `doctor` environment and state checks
- [x] Extend `status` with manifest state, prefix, step count and undo count
- [x] Add `clean` scopes for artifacts, cache, logs and all
- [x] Add dry-run support for uninstall and clean

Phase commit: `ee4d259`

### Phase 7 — Documentation and smoke tests

- [x] Add `README.md` in the required order: Usage, legacy uninstall, future work
- [x] Document commands, options, paths, state, reports, exit codes and checksum pinning
- [x] Add a step-by-step legacy uninstall guide, including manual apt-source editing
- [x] Document legacy changes that cannot be reverted with certainty
- [x] Remove the obsolete `options.md` and `flowchart.md`
- [x] Add `tests/smoke.sh` with dry-run install, native Proton placeholder, uninstall, clean and doctor checks
- [x] Re-run shellcheck and the smoke test

Phase commit: `dbe543d`

## Follow-ups (not part of the completed phases)

- [x] Run `spike/proton-native/run.sh` and inspect `native-build.log`
  - 2026-11-24 spike on Ubuntu 22.04 stopped after 5 seconds at
    `obj-fonts/source-han/msyh.ttf` with `afdko: command not found` (exit 127).
  - `ttx`/`python3-fonttools`, `ninja` and `nasm` are also absent. The spike now
    uses the bundled Meson 1.8.x instead of Ubuntu 22.04's Meson 0.61.
  - The generated native Makefile now pins `SOURCE_DATE_EPOCH` and the spike
    preflights the required host commands.
- [x] Install the missing native host tools and rerun the spike to reach the
      compiler stages
  - 2026-11-25 rerun on Ubuntu 22.04 stopped in the preflight with
    `missing native Proton build commands: ttx`: the `python3-fonttools`
    package provides the `fontTools` module but no `ttx` console script.
  - The spike now falls back to a generated `ttx` wrapper that calls
    `python3 -m fontTools.ttx`, so only a missing `fontTools` module counts as
    an error.
- [x] Rerun the spike with the font tools installed and classify the failures
  - 2026-11-25 second rerun reached the real build stages and failed in three
    independent places: `.dav1d-i386-configure` (missing `i686-linux-gnu-gcc`),
    the wine-mono `configure` ("C compiler cannot create executables", missing
    `i686-w64-mingw32-g++`/`x86_64-w64-mingw32-g++`) and the Source Han font
    step (`sfntedit` could not find `<target>.tmp`).
  - An isolated run of the font recipe (`makeotfexe`, `tx`, `sfntedit`) with the
    host `afdko` 3.6.2 succeeds and reproduces the expected 16,530,364-byte
    `nsimsun.ttf`, so the font failure is not a toolchain problem. Two `make`
    runs overlapped in the same build directory - one "Host information" banner
    but two "Build finished" summaries in one log - so one run moved the `.tmp`
    file the other still needed. The spike now takes an exclusive `flock` and
    rotates the previous log instead of truncating it.
  - The spike now preflights `i686-linux-gnu-gcc` and the MinGW C/C++ compilers,
    probe-compiles with each of them, records compiler and afdko versions in the
    log, uses `--output-sync=target` for readable logs and prints a deduplicated
    failure summary.
  - `build proton --build-mode=native` planned the native dependency set
    (`afiProtonBuildPackages`); the build itself stayed a placeholder. Both were
    removed again on 2026-11-25, see the decision below.
- [x] Evaluate the resulting native build and decide whether to replace the
      `build proton --build-mode=native` placeholder
  - **2026-11-25 decision: abandoned.** The container build is the only supported
    Proton path. The host would have to replicate the whole SteamRT toolchain
    (i686 cross-GCC for the i386 `dav1d`/`libsoup` builds, MinGW C/C++ for
    `wine-mono`, `afdko`/fontTools for the bundled fonts, bundled Meson), and the
    two hard blockers found by the spike were not worth chasing.
  - Removed: `--build-mode`, `buildProtonNativePlaceholder`,
    `afiProtonBuildPackages`, `depsPlanProtonBuild` and the
    `spike/proton-native` directory together with its `.gitignore` entry.
  - `build proton` now always builds in the SteamRT container and passes
    `--container-engine=docker` to `configure.sh`.
  - 2026-11-25 follow-up: only Docker is accepted (rootful or rootless, detected
    via `docker info` and reported); Podman and other Docker wrappers are
    rejected with a start hint. `--build-mode` lost its special error and is now
    reported like any other unknown option. New opt-in
    `--remove-build-image` removes exactly the SteamRT image version the build
    used (resolved via the generated Makefile's `get-steamrt-image`, recorded
    with its image ID in `fusion-proton-build/.steamrt-image`), and only after a
    fully successful build; a kept image is recorded as `docker-image:<ref>` in
    the manifest, a removed or never pulled image leaves no entry.
- [ ] Perform a real end-to-end install on Ubuntu 22.04 and 24.04
- [ ] Validate the full Wine build dependency list by compiling Wine
- [ ] Validate prebuilt Wine/Proton archive layouts and extraction paths
- [ ] Test `--remove-packages` and `--remove-system-changes` on a disposable system
- [ ] Decide whether checksum pinning gets a dedicated CLI option

## 2026-11-30 — Proton runtime Python (pyenv fallback)

`install --runtime proton` failed on Ubuntu 22.04 while creating the Wine prefix:
`SyntaxError` in `runtime/GE-Proton11-Fusion/protonfixes/util.py:37`
(`type StrPath = str | Path`, PEP 695). The bundled `umu-protonfixes` requires
Python 3.12+, while 22.04 ships 3.10. The `proton` script uses
`#!/usr/bin/env python3` and imports `protonfixes` unconditionally, so no
environment variable can skip it. The upstream import chain has exactly two
3.12/3.11-only blockers: that type alias and `from datetime import datetime, UTC`.

Decision:

- Use the system `python3` when it is at least 3.12 (Ubuntu 24.04).
- Otherwise provision the pinned CPython 3.12.16 with pyenv. pyenv must be
  installed and in `PATH`; `$PYENV_ROOT/bin/pyenv` and `~/.pyenv/bin/pyenv` are
  probed as fallbacks. The CPython apt build dependencies are a separate
  confirmed package group.
- Expose the chosen interpreter through `$INSTALL_DIR/bin/python3` and `python`
  shims that `exec` it. Only Proton invocations (prefix creation, launcher and
  identity-manager helper) prepend that directory to `PATH`, so the shim never
  affects the rest of the system.
- Record `pythonVersion`, `pythonInterpreter` and `pythonManaged` in the
  manifest; `status` and `doctor` report and validate them.
- A provisioned pyenv version is recorded as an artifact and as an undo entry.
  `uninstall --remove-system-changes` removes it only when this installer created
  it and no other registered installation references the same version.

Rejected:

- Patching the bundled `util.py`: the patch would have to be repeated for every
  runtime update and would hide further incompatibilities.
- Always provisioning via pyenv: unnecessary on Ubuntu 24.04, where the system
  Python already satisfies the requirement.
- Pre-fetching the CPython tarball through `downloadFetch`: the interpreter build
  is a one-time operation, so python-build downloads it directly. Consequence:
  `--offline` cannot provision a missing interpreter and fails with a hint.

Follow-ups:

- [ ] Validate a real pyenv CPython build and Proton prefix creation on Ubuntu 22.04
- [ ] Validate the system-Python path on Ubuntu 24.04

## 2026-11-30 — Standalone Proton via umu-launcher

The Python fix exposed the next blocker: `files/lib/wine/x86_64-unix/ntdll.so`
from the Proton archive requires `GLIBC_2.38`, while Ubuntu 22.04 provides 2.35.
GE-Proton is built in the SteamRT 4 SDK; upstream states that using it outside
Steam is only supported through umu-launcher, which provides the Steam Runtime
container.

Decision:

- Run Proton through pinned umu-launcher 1.4.4 (zipapp).
- Install the zipapp in `$INSTALL_DIR/umu`. Generate two wrappers in
  `$INSTALL_DIR/bin`: `autodesk_fusion_umu.sh` (sets `WINEPREFIX`, `PROTONPATH`,
  `GAMEID` and executes the zipapp) and `autodesk_fusion_proton.sh` (accepts the
  `proton run <exe>` shape used by the launchers).
- Route prefix creation (`wineboot -u`), winetricks, client/WebView2 installers,
  MSI extensions and registry imports through umu.
- Download the Steam Runtime required by Proton into
  `${XDG_DATA_HOME:-$HOME/.local/share}/umu` on first use (roughly 2–3 GB).
  `--offline` cannot provision it.
- Add a confirmed `umu` package group with the i386 architecture and 32-bit Mesa
  GL packages (`libgl1-mesa-dri:i386`, `libglx-mesa0:i386`) plus `libzstd1`.
- Record the umu data directory as an artifact and as an undo entry when this
  installer creates it. `uninstall --remove-system-changes` removes it only when
  no other registered installation uses it.
- Keep the Python 3.12+ host interpreter for the umu zipapp (system first, pyenv
  fallback) and keep the `python3`/`python` shims; the umu wrapper invokes the
  shim by absolute path, so the old PATH-based Proton launcher hook is gone.

Rejected:

- Failing early and requiring `--runtime wine-fix`: leaves the advertised
  standalone Proton path unusable on a supported system.
- Requiring Steam: contradicts the standalone Proton feature and does not help
  Ubuntu 22.04 users without Steam.
- Building against an older SteamRT 3 SDK: GE-Proton 11 targets SteamRT 4 and the
  build system/toolchain is not known to support the older SDK.

Consequences:

- First Proton use needs network access and 2–3 GB of extra space for the Steam
  Runtime.
- Docker remains required only for `build proton`, not for running Proton.
- The generated launchers still export the old `STEAM_COMPAT_*` variables for
  compatibility; the umu wrapper unsets them before invoking umu.

Follow-ups:

- [ ] Validate the umu Steam Runtime download and Proton prefix creation on Ubuntu 22.04
- [ ] Validate winetricks, client installation, MSI extensions and registry imports through umu
- [ ] Validate the umu path on Ubuntu 24.04 (system Python, no pyenv)
- [x] Confirm the prebuilt GE-Proton archive contains `toolmanifest.vdf` and
      `protonfixes/winetricks`

### Decision: validate the Proton container contract before installing umu

umu only runs Proton inside the Steam Runtime when the compatibility tool declares
the runtime it needs. `CompatLayer.required_runtime` falls back to
`RUNTIME_VERSIONS["host"]` when `require_tool_appid` is missing, and
`_wrapped_cmd` then starts the tool with the host loader — the exact
`GLIBC_2.38` failure on Ubuntu 22.04. The prebuilt archive was inspected
(streamed out of the tarball): its `toolmanifest.vdf` declares
`require_tool_appid "4183110"` (steamrt4), so umu 1.4.4 builds
`steamrt4/_v2-entry-point --verb=waitforexitandrun -- <proton>/proton`, verified
against the umu 1.4.4 sources with a stubbed runtime.

Decision:

- Parse `require_tool_appid` from the Proton runtime and map it to the umu
  variant (`1391110`→`steamrt2`, `1628350`→`steamrt3`, `4183110`→`steamrt4`,
  `4185400`→`steamrt4-arm64`). Fail the umu step with an explanation when the
  field is missing or the appid is unknown, instead of ending up on the host
  loader.
- Record `umuRuntimeAppid` and `umuRuntimeVariant` in the manifest, print the
  variant in `status` and verify it in `doctor` (including a mismatch warning
  when the recorded variant differs from the Proton manifest).
- Warn (not abort) when `/proc/sys/user/max_user_namespaces` is `0`, since
  pressure-vessel cannot create the container then.
- Keep `wineboot -u` as the prefix-creation command; it is forwarded to Proton
  inside the container.

Rejected:

- Patching `toolmanifest.vdf` to add an appid: hides a broken runtime instead of
  reporting it, and would diverge from what `--install-to-steam` copies.
- Setting `RUNTIMEPATH`/`UMU_NO_PROTON` to force a runtime: umu only honours
  those when `PROTONPATH` is unset, which would drop this specific Proton build.

### Decision: treat the download cache as unverified state

After the container fix the prefix step succeeded in 54s, then the run needed 20
minutes of winetricks and finally failed with
`Fusion client installer is missing`. The `downloads` step had been skipped
because the manifest recorded it as done, while the work directory no longer held
the files. The cache also had no completeness check at all: the Fusion installer
is 1.66 GB and WebView2 294 MB (`Content-Length` from the servers), and the
earlier "downloads ok (14s)" could never have fetched them; a truncated file
would have been reused silently because no checksum is pinned.

Decision:

- Record the required download set (`afiRequiredDownloads`) and add
  `downloadCheck` as the check function of the `downloads` step, so a resumed run
  re-runs the step when a file is missing or its size no longer matches the
  `.meta` sidecar.
- Validate completeness against the server when no SHA-256 is pinned: compare the
  final `Content-Length` of a `HEAD` request with the cached file, and with the
  file right after downloading. Skip the check when the server reports no size
  and never query it with `--offline`.
- Call `downloadVerify` at the start of the `winetricks` and `client` steps so a
  broken cache fails in seconds instead of after the prefix work, and include the
  directory listing in the client error.
- Split the winetricks verbs into sandbox / `.NET` / components / follow-up
  groups, each with its own log and a 40-minute timeout. The verb list matches
  upstream; `dotnet20` before `dotnet48` is required by wine bug 41727. A timeout
  or failure now reports the log file and mentions that a Windows dialog may be
  waiting, instead of only `Command failed`.

Rejected:

- Pinning hashes for the Autodesk and Microsoft artifacts: the URLs are rolling,
  so a pinned hash would break on every upstream update. Size comparison catches
  truncation, and `.meta` still records the real hash for reference.
- Running winetricks verbs without a timeout: a modal dialog stalled the step for
  20+ minutes with no feedback.

Follow-ups:

- [ ] Confirm from `logs/winetricks_dotnet.log` whether `dotnet48` really
      succeeds inside the steamrt4 container, or only appears to (the .NET 4.0
      dialog suggests the 4.x installer may be aborting).

### Decision: create the Downloads link after winetricks, not before

The download validation added above paid off immediately: the client step's new
directory listing proved `FusionClientInstaller.exe` was present in
`build/downloads` all along, so the missing-file diagnosis was wrong. The real
cause is the `sandbox` verb: it calls winetricks' `isolate_home`, which replaces
every symlink below `drive_c/users/<user>` that points into `$HOME` with a real
empty directory (winetricks `load_isolate_home`). The prefix `Downloads` entry is
exactly such a symlink, and the installer created it *before* running winetricks,
so `sandbox` destroyed it. `C:\users\steamuser\Downloads` then pointed at an
empty directory: WebView2 timed out after 10 minutes and the client installer
"was missing". `clean` would not have helped.

Decision:

- Add `installEnsureDownloadsLink`, which creates the link idempotently, detects
  a foreign symlink or a real directory left behind by `sandbox`, removes an
  empty directory (or moves a non-empty one to
  `Downloads.afi-backup-<timestamp>`), and links to `$WORK_DIR/downloads`.
- Call it after the last winetricks group, before the registry import, WebView2
  and DXVK steps, and again at the start of the `client` and `extensions` steps
  so a resumed run that skips winetricks still has a working link.
- Keep the earlier download validation: it is what surfaced the evidence, and it
  still protects against truncated 1.66 GB/294 MB downloads.

Rejected:

- Dropping the `sandbox` verb: it is part of the upstream recipe (removes Z: and
  desktop integration). Re-creating the link afterwards is the smaller change.
- Copying the installers into the prefix instead of linking: the Fusion installer
  alone is 1.66 GB.
- Running the registry import, WebView2 and client steps inside the winetricks
  step before `sandbox`: they need the sandbox result.

### Decision: do not disable bcp47langs on Wine 11

Fusion installed correctly and the launcher started it, but it exited with code
5 right after the splash. The Proton log showed `Unhandled page fault on read
access to 0x000000F0` inside `NsTypes10.dll` (0xC0000005, which the shell sees as
exit 5), and Fusion's own crash marker recorded the startup chain
`Startup Fusion360::main → Application UI Ready → Modeling Ready → Application
Ready`. Fusion's Service Utility then offered "Repair" with "Launch Fusion"
greyed out.

The upstream `bcp47langs=""` override was the cause. An empty DllOverride
*disables* the DLL; upstream added it as a Wine < 11 workaround and notes that
Wine ≥ 11 no longer needs it, but this project requires Wine 11.1/Proton 11
everywhere, so disabling it leaves Fusion's language/region lookup returning null
while the "Application Ready" task runs.

Verification on the Ideapad (Ubuntu 22.04, Intel iGPU + NVIDIA RTX 3050 Ti,
GE-Proton11-Fusion via umu/steamrt4):

| Test | Graphics | `bcp47langs` | Result |
|------|----------|--------------|--------|
| A | DXVK (`VirtualDeviceDx11`) | override present | crash, exit 5 |
| B | DXVK | removed | no crash, reaches `[ADP] Product Release ID: 2706` |
| C | OpenGL (`VirtualDeviceGLCore`) | removed | no crash, same progress |

So the graphics mode was not involved: graphics has been restored to OpenGL and
the crash still disappears once the override is gone.

Decision:

- Remove `bcp47langs` from `installWriteProtonOverrides` (the `.reg` import) and
  from the `REG ADD` list used for `wine`/`wine-fix`.
- Move all DLL overrides into their own `overrides` step (`installStepOverrides`,
  check `installOverridesCheck`, `system.overrides=applied`) between `winetricks`
  and `client`. The step deletes a leftover `bcp47langs` key, so a resumed
  `install` repairs existing prefixes; `doctor` reports a legacy key and the
  Fusion-side state (client, WebView2, graphics driver).
- Add `autodesk_fusion_diagnostics.sh`: the generated launcher captures Fusion's
  exit code, explains 5 as `STATUS_ACCESS_VIOLATION` and writes
  `logs/last-launch.log` with the AppLog, crash marker and Proton errors.

Rejected:

- Keeping the override for `wine`/`wine-fix`: both require Wine 11+, so the
  workaround cannot help and only breaks Fusion.
- Switching to DXVK as the fix: measured above, it changes nothing.
- Patching Fusion's `Qt6WebEngineCore.dll` (upstream option in this area): our
  installer never replaces it, and the crash is in `NsTypes10.dll`.

Follow-ups:

- [ ] Fusion now stops at "Initializing" with `BaseAuth not initialized; cannot
      fetch access token` — the known sign-in handoff issue (upstream #512/#554).
      Upstream's workaround runs `AdskIdentityManager.exe "<retry link>"` inside
      the prefix; the container-to-host browser handoff still needs a solution.
- [ ] Hybrid GPU detection currently takes the first `lspci` vendor (Intel before
      NVIDIA here) and therefore selects OpenGL; preferring DXVK when an
      NVIDIA/AMD device is present would use the dGPU.

### Follow-up: the Service Utility is not always a crash

After the bcp47langs fix Fusion still showed the Service Utility on some runs, and
the new `last-launch.log` appeared to prove the same `NsTypes10` fault was back.
Investigation on the Ideapad (2026-12-01 16:24) showed otherwise:

- the bundle's "page fault" came from a **stale** `~/steam-0.log` (13:54): the
  helper grepped the newest Proton log without checking its age;
- no AppLog was written for the 16:19 attempt, and Fusion's main process had shut
  down at "Application Ready" while a second Fusion process stayed alive as the
  Service Utility;
- with every process killed and one clean launch, Fusion again passed
  `[ADP] Product Release ID: 2706` and showed "Initializing - Autodesk Fusion".

Decision:

- The launcher holds a `flock` on `logs/launcher.lock` and exits 6 with a message
  when an instance is already running, instead of starting a second one.
- The diagnostics helper only includes files newer than the launch start and says
  explicitly when no AppLog was produced for that launch.
- The `desktop` step's check compares an `afi-launcher-version` marker embedded in
  the generated launcher, so a resumed `install` refreshes an outdated launcher
  (a plain "contains the diagnostics call" check was not enough).
- `bcp47langs` stays removed: it was a real, deterministic crash, but it is not
  the only startup problem.

Open: Fusion still parks at "Initializing" with `BaseAuth not initialized; cannot
fetch access token`, and the identity service never starts (`IdServices.log` was
last written at 14:51) — the sign-in handoff above is the remaining blocker.

### Follow-up: the remaining blocker is the Autodesk Identity Manager

Later runs on the Ideapad (2026-12-01 16:24–16:55) narrowed the state further:

- The `NsTypes10` crash at "Application Ready" is **intermittent** even with a
  clean prefix and `bcp47langs` absent (crashed at 16:52, survived at 16:53).
  OpenGL and DXVK have both crashed *and* both survived, so the graphics driver is
  not the discriminator. `winetricks win10` avoided the crash once but did not
  change the stall, so `win11` stays the configured mode.
- Killing Fusion/umu with SIGKILL repeatedly leaves the prefix's wineserver in a
  state where Proton starts but the Windows process never launches; killing the
  wineserver too restores normal behaviour.
- Fusion stops after `performInitialization1` and the ADEXMTSV token messages and
  never spawns `AdskIdentityManager.exe` (no `msedgewebview2`, no
  `QtWebEngineProcess`, no new `IdServices.log` entries). Its only socket was a
  CUPS connection; pointing CUPS at a dead port prevented the Windows process from
  launching at all, so printer enumeration is not the cause.

Decision:

- Add an opt-in `AFI_START_IDENTITY=1` to the launcher: start
  `AdskIdentityManager.exe` through the runtime first, wait five seconds, then
  launch Fusion, logging to `logs/identity-manager.log`.
- Record the `IdServices.log` tail, or its absence, in `last-launch.log`, and
  point at `AFI_START_IDENTITY=1` when there was no identity activity.
- Bump `afiLauncherVersion` to 3 so existing installs pick the change up on the
  next `install`.

To test: run the launcher with `AFI_START_IDENTITY=1` on the Ideapad and check
whether Fusion passes "Initializing" and reaches sign-in; if the identity manager
alone is not enough, compare `FusionLauncher.exe` with `Fusion360.exe`.

### Root cause: the webdeploy streamer never completed

Deep dive on the Ideapad (2026-12-02) closed the loop:

- `FusionClientInstaller.exe` is a self-extracting bootstrap for the webdeploy
  streamer (`streamer.exe`). A silent pass (`--quiet`) can finish while the
  streamer is incomplete: `FusionLauncher.exe.ini` stayed the 154-byte
  "place-holder" text and the production tree was missing ~11,600 files.
  `FusionLauncher.exe` reported "Error Launching Streamed Application", and
  `Fusion360.exe` stopped at "Loading additional modules".
- Running the installer **without `--quiet`** opened "Autodesk Application
  Installer" (streamer.exe); the streamer repaired the tree (89,032 → 100,695
  files) and rewrote the ini
  (`cmd = …39e8a3d5…\Fusion360.exe`, `global = True`).
- Fusion then reached the sign-in dialog (`Ns::BaseAuth::…login START`,
  `QTSignInDialog`, `HEAD 200`), so the earlier "identity stall" was a symptom of
  the incomplete installation, not an identity problem.
- The intermittent `NsTypes10` crash at "Application Ready" still occurred once
  in between; it is independent of this and remains intermittent.

Decision:

- `installStepClient` verifies `FusionLauncher.exe.ini` after the two silent
  passes. When it is still a placeholder it runs the installer without `--quiet`
  (30-minute timeout), waits up to 60 seconds for the ini, and fails clearly
  otherwise. Its check re-runs the step on resume when the ini is a placeholder or
  `Fusion360.exe` is missing, so existing broken installs are repaired.
- The launcher prefers `FusionLauncher.exe` when the ini is configured and falls
  back to `Fusion360.exe`.
- `afiLauncherVersion` is 4 so existing installs refresh the launcher.
- `last-launch.log` lists leftover Autodesk helpers (`ADPClientService`,
  `AdskIdentityManager`, `FusionLauncher`, `streamer.exe`).

### Browser sign-in: the missing AdSSO server

Investigated on the Ideapad (2026-12-02) after the sign-in round trip failed while
the browser reported a completed login.

Evidence chain:

- The `adskidmgr://login?code=…` callback is delivered correctly. `xdg-mime`
  resolves `x-scheme-handler/adskidmgr` to our `adskidmgr-opener-<id>.desktop`,
  and a capture wrapper around the handler produced exactly one URI (1203 chars).
- Replaying that URI through `autodesk_fusion_idm.sh` reached the Identity
  Manager, which parsed it and then refused it:

  ```
  Command line arguments: adskidmgr:/login?code=…
  Custom URI: Found valid http route: /login
  Send oauth2 code skipped. No SSO server is running.
  ```

- `SSOClient.config` (UTF-16BE) names the process it wants: `appName`/`exeName`
  `AdSSO.exe`, process `Autodesk.AdSSO.DefaultProcess-v2`, server
  `Autodesk.AdSSO.DefaultServer-v2`.
- `AdSSO.exe` does not exist anywhere in the prefix. Fusion ships only
  `AdSSOServices.dll` (the IPC client), there is no `Autodesk AdSSO` directory,
  no `adsso` entry in `user.reg`/`system.reg`, none of the seven cached MSIs in
  `drive_c/windows/Installer` contains it, and the 40 MB
  `webdeploy/meta/registry` SQLite database only indexes the two DLLs.
- On Windows it comes from the separate “Autodesk Single Sign-On Component”
  (`AdSSO.msi`, installed to `C:\Program Files\Autodesk\Autodesk AdSSO\`),
  normally delivered by Autodesk Access/ODIS — a bootstrap that does not run
  under Wine and is not part of Fusion's webdeploy payload.

So the remaining blocker is not Wine, Proton, umu, graphics or the registry
overrides: the SSO server process is simply absent, and Autodesk does not ship it
with Fusion.

Decision:

- Do not vendor or guess a download URL for `AdSSO.msi`; it is a separate
  proprietary Autodesk product that requires a signed-in Autodesk Account.
- Detect the condition instead of failing silently: `doctor` reports
  `AdSSO.exe is missing`, and `last-launch.log` prints the
  “no SSO server is running” line from `IdServices.log` together with an
  explanation pointing at the README.
- Document a supported manual path: install a user-supplied `AdSSO.msi` into the
  prefix with
  `autodesk_fusion_proton.sh msiexec /i 'Z:\…\AdSSO.msi' /qn` and relaunch.

Rejected alternatives:

- Patching `SSOClient.config` to point at another process: the component speaks a
  versioned IPC protocol (`Autodesk.AdSSO.DefaultServer-v2`) that only
  `AdSSO.exe` implements.
- Treating it as an identity-manager problem (`AFI_START_IDENTITY=1`): the IDM
  starts fine and heartbeats with Fusion; it is the SSO server it forwards to
  that is missing.
- Retrying the callback with a fresh authorization code: the code is fine — the
  IDM discards it before any network exchange.

### Follow-up: AdSSO is not in any obtainable package (2026-12-02)

Because a stale-or-clean reinstall cannot create a component nobody ships, we
swept every Autodesk package reachable without a Windows machine and confirmed
the negative:

- **Fusion installer** (1.61 GB, 675 files): no `adsso` entry.
- **Identity Manager 1.21.2 UCT** (220 MB): dependency list is exactly
  `ADPSDK, CER, DeveloperToolset, WebView2, VCRedist2022x64`;
  size split WebView2 149 MB / IDM 24 MB / CER 22 MB / AdpSdk 15 MB /
  devtoolset 7.6 MB — nothing unaccounted for. Its `AdpSdk` payload still ships
  the legacy client contract (`AdSSO.exe`, `Autodesk.AdSSO.DefaultProcess-v2`,
  `searchPaths: ""`).
- **Autodesk Shared Components 2027.3** and **Autodesk Access 2.24** (753 MB,
  ODIS bootstrap): no SSO component; Access only carries `cer.msi`.
- **Desktop Experience Services 7.0.16** (17 MB): a single
  `adp-desktop-sdk.zip` — the client (`AdSSOServices.dll`,
  `AdSkIdentitySDK.dll`, `SSOClient.config`).
- **Desktop Connector 2027.3** (2.07 GB, 231 entries) — the closest thing to a
  full Autodesk component carrier: `ODIS`, `Access`, `AccessConnector`, `ASC2`,
  `CDX.msi`, `CER`, `HIVE`, `AdpSdk`, `AdskIdentityManager`, `c3doe`,
  `devtoolset`, `dwgshared`, `spatialreference`, WebView2/.NET/VC redist.
  `grep -ci adsso` = **0**, also 0 in the extracted ODIS/Access subsystem.

We also tested the hypothesis that the modern Identity Manager absorbed the SSO
server. `AdskIdentityManager-Installer.exe` 1.21.2 installs cleanly in the prefix
(unattended, `exit=0`, 15 s, needs a display: Wine aborts with
`err:winediag:nodrv_CreateWindow` without one) and its
`AdskIdentityManager.config` is titled “SSO server config file” with
`processName: Autodesk.IDSDK.DefaultProcess-v2` — but running it produces the
same sequence as 1.19.0.6: `SSO Server is ready`, then
`[IdIPCServer WARN] AdSSO server app does not found` every 30 s, and it discards
the callback code with `No SSO server is running.` The new payload adds only
`SSOPlugin/IdSDKPlugin.dll` (client plugin) plus `html/sign_in.html` and
`WebView2Loader.dll`.

There is also no evidence of a deferred/live install: the prefix has no ODIS
runtime or component cache, no failed-install record (`webdeploy/meta/registry`
is a file index), and `upi2.log` reports `Number of UPI2s: 0`.

Decision: stop hunting. `AdSSO.exe` is a separate Windows-only Autodesk
component; the supported path stays “install a user-supplied `AdSSO.msi`”, with
`doctor` and `last-launch.log` naming the missing prerequisite. The experiment
left the Ideapad as found (standalone IDM uninstalled, probe dirs removed,
`Program Files/Autodesk` back to `webdeploy` only).

Rejected alternatives:

- Upgrading the Identity Manager as a fix: tested, still client-only.
- Reproducing the old working setup: it predates the IDM v2 + AdSSO split, and
  the installer always fetches the current production build.
- Fetching AdSSO from Autodesk's public endpoints: the ODIS update feed
  (`emsfs.autodesk.com/utility/odis/1/update/prd/update.xml`) only lists ODIS
  installers, and component payloads are token-gated (`dds.autodesk.com`).

### Root cause: the callback never reached the running container (2026-12-02)

Supersedes “Browser sign-in: the missing AdSSO server” and “AdSSO is not in any
obtainable package”. AdSSO was a red herring: `[IdIPCServer WARN] AdSSO server
app does not found` appears every 30 s on a **working** Windows machine too, and
no `AdSSO.exe` exists there either. Comparing against that machine's disk
(mounted read-only) gave the real picture.

Three independent blockers:

1. **Wrong Identity Manager.** Fusion's bundled copy ships
   `quitOnIdleDelay = P0Y0M0DT0H0M1S` (one second); the vendor package ships
   `P0Y0M0DT0H5M0S` (five minutes). The SSO server therefore died between the
   browser launch and the callback. A/B on the same prefix, same start-up:
   1 s → gone at t+40 s, 5 min → alive at t+100 s. Windows uses the vendor copy
   via `HKLM\SOFTWARE\Autodesk\AdskIdentityManager`; installing the vendor
   package makes `AdskIdentitySDK` pick it up the same way.
2. **No second container.** The `adskidmgr` handler ran through
   `umu` → a new pressure-vessel container, which hangs while Fusion's container
   is up (reproducible with `cmd.exe`). Two handler processes sat stuck for
   minutes holding a valid code, which is why “the browser did nothing”.
3. **umu's own re-entry does not match.** `UMU_CONTAINER_NSENTER=1` makes umu
   look for `com.steampowered.App<md5(prefix)>` while the container publishes
   `com.steampowered.App0`; it retries five times and then starts a second
   container. Our handler therefore queries `steam-runtime-launch-client --list`
   itself and calls `--bus-name=<found> -- <runtime>/proton runinprefix …`
   directly.

Verification (Ideapad, 2026-12-02 15:26): `Sending oauth2 code signal to all 1
SSO server processes` → `Custom uri query signal received from another process
through AdOAuth2Code-1488` → `GetOAuth2AccessToken … Succeeded, status = 1000`
and Fusion's AppLog `IDSDK immediatly returned success in sign-in dialog`,
`login end`.

Lessons that cost time and are recorded here so they are not repeated:

- `AdskIdentityManager.config` is **signed**; editing it logs
  `Verification failed … BCryptVerifySignature failed: 0xc000a000` and makes the
  identity manager spin. Never patch it.
- `find -name steam-runtime-launch-client` returns the **arm64** binary first on
  x86-64; select `pressure-vessel` vs `pressure-vessel-arm64` by `uname -m`.
- Inside the container the **real Proton** must be used. Passing our umu wrapper
  starts yet another container instead of re-entering.

Launcher fixes that came out of the same session: it now reports a held lock via
`notify-send`/`zenity` (a second start used to exit 6 silently, which looked like
“the desktop file does nothing”), and it ends the session about 10 s after no
Fusion process remains — otherwise the lingering Identity Manager kept the
wrapper and the lock alive. The watchdog matches `^C:.*Fusion` because the
wrapper processes carry the executable path in their argv.

### Follow-up: the Identity Manager payload is public (2026-12-02)

Rather than requiring the user to fetch a 220 MB UCT package from Autodesk
Account, the payload can be fetched directly. The package manifest inside the
UCT installer names its own payload path:

```
<Identity><UPI2>{DA0DAFFC-6DE7-399A-9FC9-0D1456C9D809}</UPI2>
<Payload><File>NetSWDLD/ODIS/prd/1.0/IDSDK/<UPI2>/pkg.identity_manager.tar.xz</File>
         sizePacked="19821788" sizeUnpacked="24709864"
```

and `dds.autodesk.com` serves that path **without any authentication** (also
mirrored on `efulfillment.autodesk.com`): `200 OK`, `Content-Length: 19821788`,
xz magic, `Server: AkamaiNetStorage`. The archive holds exactly one file,
`x64/AdskIdentityManager/AdskIdentityManager-Installer.exe` - the same
InstallBuilder payload we installed by hand. Note the pinned UPI2 resolves to
**1.19.2** (build 1.19.2.0, the version Windows runs); a newer Identity Manager
needs a different UPI2, which has to be taken from its own package manifest. This is the same class of link the
upstream project uses for the Fusion admin installer: version-pinned by a
product UPI2, not by an account.

Decision: provision it automatically.

- `afiIdentityManagerUrl`/`afiIdentityManagerSha256` are pinned in
  `60_download.sh`, next to winetricks and the Fusion installer.
- new `idm` step (after `overrides`, before `client`): fetch (or take
  `--idm-installer`), extract, run `--mode unattended`, then verify
  `Autodesk Identity Manager/*/AdskIdentityManager.config`. The step is skipped
  when that file exists, so resumes stay cheap; it records the directory as an
  artifact.
- the step is Proton-only (the validated runtime) and requires a display, which
  the installer now states instead of failing obscurely.
- `AFI_START_IDENTITY` in the launcher is removed: it existed for the wrong
diagnosis and no longer has a purpose.

A caveat recorded for the future: the CDN exposes no directory listing (`404`
on the IDSDK paths), so a new Identity Manager can only be picked up by bumping
the pinned UPI2 and checksum deliberately.

### Branch test/wine-fix: prebuilt runner and Identity Manager on stock Wine

While testing the `wine-fix` runtime (native window borders, sign-in without a
container) two problems surfaced.

**The prebuilt runner carries an update wrapper.** The June release we pinned
(`Pre_Build_Wine/Proton_01.06.26`) ships `bin/wineboot` as a shell script that
asks "You are using an outdated version…" on `--init`, opens the project page
and runs `kill $PPID` when accepted, otherwise `exec wineboot-bin`. It comes from
their documented update flow (a `fusion-runner.conf` next to the runner is
compared against the newest release), and it fired because we extract the archive
ourselves without writing that file. Current release `Version_3` ships
`bin/wineboot` as a symlink to `wine` and has no `wineboot-bin` at all, so the
wrapper is gone upstream.

Decision: pin `Version_3` with a SHA-256, and do not add a `wineboot-bin` guard
(the prompt no longer exists and a guard would only mask a future re-introduction
silently — an obvious failure is better).

**The prebuilt runner requires glibc 2.38.** `lib/wine/x86_64-unix/ntdll.so`
imports `GLIBC_2.38` in both releases, so it cannot run on Ubuntu 22.04 (2.35).
`--runtime-source=auto` used to prefer the download unconditionally, which is how
this was hit.

Decision: `installGlibcAtLeast` (numeric compare via `sort -V`); `auto` builds
locally when the host glibc is too old, and an explicit `prebuilt` fails with a
hint to use `build`.

**The Identity Manager installer crashed on stock Wine** (`exit=139`, no Wine
trace, `--help` included): running it from a host directory makes Wine report
`could not open working directory`, and the InstallBuilder payload dumps core.
The same binary installs cleanly when started from inside the prefix.

Decision: stage it at `drive_c/temp/afi-idm-setup.exe`, run from that directory
with `C:\\temp\\afi-idm-setup.exe`, and delete the copy afterwards. Verified on
the branch: 1.19.2 installed, registry key written, `quitOnIdleDelay` 5 minutes.

### Follow-up: handler naming, xdg-mime fallback, doctor wording (2026-12-03)

Three small findings from the wine-fix test:

- **Two installations registered identically named `adskidmgr` handlers**, so the
  browser showed a chooser where both entries read the same. The desktop entry
  now carries the runner and install id:
  `Autodesk Fusion Identity Manager (<runtime>, <install id>)`.
- **`xdg-mime query default` still reported the older handler** while `gio mime`
  and `~/.config/mimeapps.list` named the new one. Cause: when the entry in
  `mimeapps.list` is not resolvable by xdg-utils' `desktop_file_to_binary`, it
  falls back to `mimeinfo.cache`, whose entries are ordered by file name - and
  the older install id sorts first. Browsers resolve through GIO, so the callback
  path was correct; left as is (cosmetic) instead of fighting xdg-utils.
- **`doctor` warned `Patched Wine available`** because it looked for the runtime
  in the *current* work directory, which need not be the one used at install
  time. It now trusts the artefact path recorded in the manifest and only falls
  back to `$WORK_DIR/fusion-wine-build/bin/wine`, with the path in the message.

### Follow-up: distinct desktop names and a wedged prefix (2026-12-03)

Two observations from launching by hand:

- the *application* entries were also identically named, so two installations
  were indistinguishable in the menu. They now carry the runner and install id,
  `Autodesk Fusion (<runtime>, <install id>)`, mirroring the identity handler.
- one launch stalled at "Initializing" while only one window was visible. The
  prefix had four orphaned `winedevice.exe` and **no wineserver**: killing
  `wineserver` leaves those daemons behind, and nothing cleaned them up, so the
  next start inherited a half-dead session (no AppLog was even created).

The launcher now, right after taking its single-instance lock:

- runs `wineserver -p`; when a server is still alive it logs it and ends that
  session with `wineserver -k` (safe: the lock proves no instance of *this*
  installation is running);
- kills leftover `winedevice.exe` whose `/proc/<pid>/environ` names the same
  `WINEPREFIX`, so the other installation on the same machine is untouched;
- and its teardown calls `wineserver -k` as well, not only `pkill wineserver`.

Launcher version 14.

### Follow-up: the Data Panel and Notification Area stay blank on stock Wine (2026-12-03)

Reported after the wine-fix sign-in: both panels open as empty boxes in Fusion's
background colour. Investigation:

- the panels are QtWebEngine views whose data layer is **FremontJs**, a Node.js
  server started as `NODEJS/node.exe … lib.fremont.nodejs.js -s ws -p <port>`;
- that server is healthy: `node.exe --version` returns `v22.22.0`, the process
  listens and holds its WebSocket connection (observed as an ESTAB socket), and
  the component registry request now succeeds
  (`GET 200 …/fcdr/v1/components?clientId=Fremont`);
- the renderer spins at ~190 % CPU and Fusion's stderr shows
  `libEGL warning: egl: failed to create dri2 screen`;
- `QTWEBENGINE_CHROMIUM_FLAGS` is a dead end: the renderer's argv is Fusion's own
  (`--no-sandbox`, `--webengine-schemes`, `--enable-features=…`), so
  `--disable-gpu` never arrives;
- `LIBGL_ALWAYS_SOFTWARE=1` cuts the spin from 186 % to 38 % but makes Fusion
  page-fault, because it explicitly requests a hardware device.

Control experiment: the **Proton** installation renders both panels (after a
short delay) and its log has no FremontJs health-check failure.

Decision: stop here. This is QtWebEngine-under-Wine rendering, not a data or
login defect; the two runtimes now cover both cases — Proton for full UI,
`wine-fix` for native window frames. Documented in the README together with the
operational rule that only one installation may run at a time (Fusion asks to
suspend the other session, since the two share host-level state).

### Correction: the blank panels are a missing DXVK, not a Wine limitation (2026-12-03)

Supersedes “the Data Panel and Notification Area stay blank on stock Wine”.
Stopping there was wrong; the missing piece was D3D11.

- QtWebEngine renders through ANGLE -> D3D11. The `wine-fix` prefix had Wine's
  builtin `d3d11.dll`/`dxgi.dll`, the Proton prefix had DXVK - which is exactly
  why Proton painted the panels and Wine did not.
- `installer --runtime wine-fix` only installed DXVK when `--gpu` selected `DXVK`
  for the *canvas*. On this machine GPU detection picked OpenGL (Intel iGPU), so
  DXVK was never installed. After `winetricks dxvk` the panels render.

The earlier observations still hold and are why environment tricks cannot help:
Fusion replaces `QTWEBENGINE_CHROMIUM_FLAGS` with its own list, and
`LIBGL_ALWAYS_SOFTWARE=1` makes Fusion page-fault.

Decision: new `dxvk` step (after `winetricks`, before `overrides`) that installs
DXVK on `wine` and `wine-fix`, marked by `<prefix>/.afi-dxvk-installed` so a
resume skips it and an existing installation picks it up on the next `install`.
Proton needs nothing. The `--gpu` path keeps using its own `DXVK.reg` import.

### Follow-up: prefer a dedicated GPU in `--gpu auto` (2026-12-03)

Detection took the first vendor found in `lspci | grep -E 'VGA|3D|Display'`, and a
hybrid laptop lists its integrated GPU first: the Ideapad reported Intel Alder
Lake before the GeForce RTX 3050 Ti, so `auto` selected OpenGL for the iGPU.

Both devices are `VGA compatible controller`, so the PCI class does not separate
them; vendor preference does. `installGpuVendorFromList` now scores all entries
(NVIDIA, then AMD, then Intel) and `installResolveGpu` reports the outcome in the
summary, e.g. `GPU driver selection: DXVK (NVIDIA)`. No extra tool calls — the
same single `lspci`.

Consequence: a *fresh* installation on a hybrid laptop now selects DXVK for the
canvas (`--gpu intel|nvidia|amd` overrides it). Existing installations are not
affected: the options file is only copied from the client step, which a resume
skips.

### Known issue: the DXVK canvas feels worse than OpenGL (2026-12-03)

A fresh `wine-fix` installation on the Ideapad, where the new `--gpu auto`
preferred the RTX 3050 Ti and therefore wrote `VirtualDeviceDx11`, renders the
panels better but the **work area** worse than the OpenGL/iGPU installation:

- selection rectangles do not disappear when the left mouse button is released,
- selecting edges with a tool active is very laggy,
- selecting a sketch plane is offset from the pointer position.

The Data Panel and Notification Area render and feel more responsive than before
(DXVK is installed by the `dxvk` step either way).

To revisit after the merge, before the Ubuntu 24.04 test. Note that the two
concerns are now independent: `--gpu intel` keeps the OpenGL canvas while the
`dxvk` step still installs DXVK for the panels, so a hybrid laptop can have both
the responsive panels and the familiar canvas. Worth checking next:

- `--gpu intel` on this hardware (expects panels to render, canvas as before),
- `dxvk.conf` tuning (e.g. `dxgi.maxFrameLatency`, `d3d11.cachedDynamicResources`),
- DXVK version differences and `PROTON_ENABLE_NVAPI`-style extras,
- whether the offset selection is a DPI/`device-scale-factor` problem instead.

### Fix: uninstall restored a MIME handler that no longer existed (2026-12-03)

Found by exercising `uninstall` for real: with two installations present, removing
the Proton one and then the wine-fix one left

```
x-scheme-handler/adskidmgr=adskidmgr-opener-20261130-135408-849724.desktop
```

in `~/.config/mimeapps.list` - the handler of the installation that had already
been removed. Each installation records `mimeDefault|<scheme>|<previous handler>`
and restores it, but the recorded previous handler can itself be gone by then
(here the Proton install had restored the wine handler, and the wine install
restored the Proton one). `gio` fell back to a valid entry, `xdg-mime` and
`mimeapps.list` did not.

`uninstallMimeDefault` now restores only a handler whose desktop file still
exists; otherwise it keeps the current default when that one is valid, otherwise
it picks any remaining `adskidmgr-opener-*.desktop`, and only clears/warns when
there is nothing left. Covered by a test that stubs `xdg-mime` and asserts which
handler is written.

### Fix: the canvas was one frame behind (2026-12-03)

Reported symptoms on the `wine-fix` installation: selection rectangles did not
disappear when the mouse was released, picking a sketch plane was offset from the
pointer, and edges were highlighted late (DXVK canvas) or not at all (OpenGL
canvas).

A/B by swizzling only `NMachineSpecificOptions.xml` proved the DXVK canvas was
not the cause; the GPU preference added earlier was exonerated. Upstream issue
cryinkfly/Autodesk-Fusion-360-on-Linux#723 names the mechanism: the canvas is a
child window, Wine renders it offscreen and copies it into the parent after each
`SwapBuffers`; in the EGL path the copy ran before the X server had applied the
frame, so it copied the previous one, and Fusion only redraws on input.

Adopted their `01-offscreen-swap-sync.patch` (adapted to Wine 11.1, credited in
`lib/70_patch.sh`): for offscreen surfaces force swap interval 0, `glFinish`
before the swap and `XSync` before the present. It is bundled at
`resources/patches/wine-offscreen-swap-sync.patch` and applied by `buildWine`
next to the existing captionless-popups patch. Result: rectangles and picking
fixed on the OpenGL canvas; the edge highlight stays missing there.

Their second patch (layered input shape, for black/stale browser panels under
XWayland) was **not** adopted: we run Xorg, so it cannot be tested here.

Known gap after the fix:

| Canvas | rectangles / picking | edge highlight |
|---|---|---|
| OpenGL (`--gpu intel`) | correct | not drawn |
| DXVK (`--gpu nvidia/amd`) | one frame behind | drawn, late |

Traced with `WINEDEBUG` to find the highlight pass, unsuccessfully: Wine 11.1 has
no `+gl` channel, `+opengl`/`+wgl` emit nothing here while `+loaddll` works, so
the GL call level is not observable without `+relay`. The selection display style
(`Simple`) and anti-aliasing were ruled out.

Proton builds keep their own Wine and do not carry this patch yet.

### Note: Wayland runs through XWayland (2026-12-03)

All testing so far was on an X11 session. The patched runtime is built with
`winex11.drv` only - Wine's experimental Wayland driver is not built - so a
Wayland desktop is reached through XWayland (mutter provides `:1` here). That
means the offscreen-swap patch keeps applying, and the layered-input-shape patch
we left out (XWayland layering) becomes relevant again: if the Browser/Comments
panels show black or stale areas on Wayland, that is the patch to try.

### Fix: apt only sees packages that are actually missing (2026-12-03)

`systemAptInstall` passed the whole group to `apt-get install`, so a fresh
installation on a machine where every package was present still invoked apt (and
thus `sudo`) to be told "already the newest version" for each one. The function
now filters with `packagePlanIsInstalled` (dpkg-query) and returns early when
nothing is left, logging `All <group> packages are already installed; nothing to
do.` Otherwise it reports how many were skipped and installs the remainder, and
the undo entry (`removePackages`) covers only what was actually installed.

Side effect worth having: a re-installation into a new `--dir` no longer needs
root when all dependencies are present, which makes unattended test runs
possible.

### Fix: stage Wine's Gecko addon so nothing prompts mid-install (2026-12-03)

During a client installation Wine showed its "Gecko is not installed" dialog,
which is not automatable and — when declined or unreachable — crashed the Fusion
streamer (`nujsbridgepythonextension10.pyd` -> `python314` -> `streamer`, null
dereference after `create_document_object` returned CLASS_E_CLASSNOTAVAILABLE,
leaving a `backtrace.txt` in the prefix).

Wine installs the addon from its own `share/wine/gecko/` directory before it
offers a download (`dlls/appwiz.cpl/addons.c`), so `installResolveWineFixRuntime`
now stages `wine-gecko-2.47.4-x86_64.msi` there: pinned URL, SHA-256
`e590b7d9...066f`, 53,898,752 bytes, fetched into the download cache once and
skipped when already present. That covers both `--runtime-source build` and
`prebuilt`, and existing runtimes pick it up on the next `install` (the early
return path stages it too).

Only the 64-bit addon is staged - Fusion is 64-bit and that is what the dialog
installed on this machine (`system32/gecko/2.47.4/wine_gecko`). System `wine`
would need root for `/usr/share/wine/gecko`, so it is not covered; Proton ships
its own runtime and did not prompt.

### Fix: stop the visible client pass once the launcher is configured (2026-12-03)

On the Wayland installation the third (visible) `FusionClientInstaller.exe` pass
spent ~23 minutes with the production tree already complete (102,946 files,
6.2 GB) and `FusionLauncher.exe.ini` configured. The streamer log ended in

```
adsk.dls.streamer.exceptions.VersionExists: No need to update. 2707.1.23 installed
```

and the process sat at 0.4 % CPU in `pipe_read` behind an open "Autodesk
Application Installer" window, waiting for a click nobody would give. Only the
30-minute `timeout` would have ended it; killing it let the step's
`installLauncherConfigured` check pass and the installation finished immediately.

The pass now runs in the background and `installWaitForLauncher` polls the
launcher configuration (5 s interval, 240 attempts): as soon as the ini is
configured - or the process exits - the pass is stopped (`kill`, then `-9`, plus
`pkill -f` on the installer path) and the existing verification follows. A
diagnostic warning is logged when the launcher does not appear in time. The
helper is covered by three tests (configured, still running, process gone).

### Follow-up: adopt the fork's window/present patches (2026-12-03)

Two observations from the Wayland (XWayland) test led to the Lolig4 fork's patch
set (`files/setup/data/fusion-patches/`):

- a black, immovable, unclosable rectangle during the browser sign-in, of the
  same size as Fusion's later "already open" dialog. That is #20 of their
  tracker: Fusion dims its main window with a layered owned tool window while a
  modal dialog is open; win32u flags any window covering its monitor as
  fullscreen, winex11 activates it and sets `_NET_WM_STATE_FULLSCREEN`, so the
  dimmer ends up above the dialog. Their
  `winex11-owned-toolwindow-not-fullscreen.patch` stops that.
- the edge highlight, which only worked on the DXVK canvas and lagged there.
  Their `win32u-vulkan-wait-for-present.patch` is the Vulkan counterpart of the
  EGL fix we adopted: `client_surface_present()` runs right after
  `vkQueuePresentKHR()`, which only queues the present, so the blit copies the
  previous frame.

Both patches are now bundled in `resources/wine-patches/` and applied by
`patchApplyBundled` (`buildWine`), next to the offscreen-swap patch. Rationale and
attribution live in the patch headers and in the README table. Rebuild pending to
verify: black overlay gone, rectangles/picking correct on both canvases, and the
edge highlight present on the DXVK canvas.

### Follow-up: the modal dialog stayed behind the dimming overlay (2026-12-03)

After adopting the dimmer patch the four canvas checks passed on the DXVK canvas
(highlight, rectangles, picking, panels), but "New Design" and "Open File" still
showed a black box. The fork's fix series has a second, separate cause:

- Fusion shows the dialog, then a layered dimming overlay owned by the main
  window, then raises the dialog above the overlay with
  `SetWindowPos(HWND_TOP, SWP_NOACTIVATE)`. `window_set_config()` returns early
  for a managed window whose rectangle did not change, so a pure z-order change
  never reaches X; the overlay was created later and stays above the dialog.
  `winex11-raise-managed-windows.patch` raises the managed window on the X side.

Bundled now (four patches total) and rebuilt in 17 s thanks to ccache.
Their other two patches (`winex11-owned-tool-windows`,
`server-expose-keep-owned-above-owner`) address palette stacking and were left
out until we see that problem.

### Correction: the dimmer and dialog were override-redirect (2026-12-03)

Neither the owned-toolwindow nor the raise-managed patch changed anything, so the
X windows were inspected with a modal dialog open:

```
0x2400026  1920x1126  override-redirect=yes  "Fusion360"                    (dimmer)
0x2400025   845x546   override-redirect=yes  "What do you want to create?"  (dialog)
0x240000b  1920x1096  override-redirect=no   "Untitled - Autodesk Fusion"   (main)
```

Both patches only act on *managed* windows, so they could not help. The reason
the windows are unmanaged is our own `wine-captionless-popups.patch`: the fork's
`winex11-owned-tool-windows.patch` header says it replaces it, because that patch
made captionless `WS_EX_APPWINDOW` popups and popups that own popups unmanaged,
which breaks `make_owner_managed()`.

Decision: adopt the fork's complete stacking series -
`winex11-owned-tool-windows` (owned tool windows become managed and get the
utility type) and `server-expose-keep-owned-above-owner` (exposes no longer lift
an owner above its owned windows, disabled owners are not lifted) - and stop
applying `wine-captionless-popups.patch`. `patchRemoveObsoleteCaptionless`
reverses it in an existing tree before the bundled set is applied.

The bundled set is now: vulkan present, offscreen swap, owned tool windows,
owned-toolwindow-not-fullscreen, raise-managed-windows, server expose.

### Fix: the modal dimmer is now optional-hidden, not merely reordered (2026-12-03)

After the stacking series the dialog reached the front, but the black rectangle
behind it stayed. Measuring it on the Ideapad (X11 window sweep while the dialog
was open) identified the overlay precisely:

```
0x0240006c 1920x1126+0+34  name='Fusion360'  op=0x0  shape=full  transient=0x0240000b (main)
```

So it *is* an owned, layered top-level window of the full work area, and the
`_NET_WM_WINDOW_OPACITY` value Wine writes is `0` - yet it still renders black,
because the property is set before mutter manages the window and mutter only
reacts to later changes. Two earlier attempts failed for their own reasons:
`XUnmapWindow` ran before Wine mapped the window, and an empty bounding shape was
undone by a later region sync. A third apparent failure was our build: `make
dlls/winex11.drv` is a directory target that does nothing, so three "rebuilds"
never recompiled `window.c` (`window.o` stayed at 17:13). With
`make dlls/winex11.drv/all` the fix finally ran and the rectangle disappeared.

Decision: bundle `winex11-hide-dimmer-overlay.patch`, opt-in via
`install --no-dimmer`. It recognises the overlay by `AFI_NO_DIMMER` +
`LWA_ALPHA` + alpha 76 and gives it an empty `ShapeBounding` region, re-applied
from `sync_window_region` and `sync_empty_window_shape` so Fusion's own region
updates cannot restore it. The window stays mapped and layered, so its Win32
state and Fusion's modal bookkeeping are untouched; the launcher exports
`AFI_NO_DIMMER=1`, `doctor` verifies the runtime carries the patch, and a
runtime without it warns instead of failing.

Rejected alternatives: dropping the overlay's visibility via
`_NET_WM_WINDOW_OPACITY` (ignored at map time), unmapping it (too early),
patching Fusion's D3D/Vulkan clear (out of reach), and enabling the patch by
default (it keys off a measured alpha, so it should stay opt-in and documented).

### Fix: uninstall left a dangling MIME handler, and manifests vanished silently (2026-12-03)

A real-condition `uninstall --all --purge` on the Ideapad exposed two gaps.

1. `~/.config/mimeapps.list` still pointed at `adskidmgr-opener-<old>.desktop`
after both desktop files were deleted. Cause is ordering: `uninstallMimeDefault`
keeps the current handler while its desktop file *still exists*, and
`uninstallRemoveDesktopEntries` deletes the files two calls later. Nothing looked
again. `xdg-mime` has no unset verb, so the only correct handling is: after the
desktop entries are gone, re-query the scheme, reassign to a surviving
`adskidmgr-opener-*.desktop` if one exists and otherwise drop the entry with the
existing `uninstallClearMimeHandler`. A dangling default is broken regardless of
`--remove-system-changes`, so this runs unconditionally.

2. `~/.local/share/umu` (703 MB) survived although `--remove-system-changes` was
given. Not a removal bug: the undo entry `removeUmuRuntime` is only written when
*this* installer creates the directory, and that directory came from the Proton
runs whose manifests were archived before the entry existed. Chosen resolution
(option (a), least magic): keep the code as is and document that a leftover from
an older installation has to be deleted by hand. No path is removed that we
cannot prove we created.

While investigating, the manifest copies turned out to be more numerous than
assumed: `$INSTALL_DIR/.installer/manifest`, `$WORK_DIR/manifests/<id>.manifest`
and the archive `$XDG_STATE_HOME/autodesk-fusion/uninstalled/<id>.manifest` (the
archive is written on every uninstall and never pruned). Deleting a copy could
silently drop the record of work still owed, so: `uninstallApplyUndo` now records
every action it skips for lack of `--remove-system-changes`/`--remove-packages`,
the archived manifest stores them as `pending.N=<action>`, and both `uninstall`
and `clean` warn with that list plus the archive path whenever a manifest is
deleted. Manifest deletion is the last step of both commands; `clean` orders the
manifest directory after logs, reports and artifacts, and stays quiet when the
record survives elsewhere (installation directory or archive).

CLI arguments stayed unchanged on purpose: no separate `clean --manifest` scope,
no new prompt. The warning carries the information and the archive carries the
state.

### Fix: the visible client pass left an unclosable installer window (2026-12-03)

After a clean-slate install a window of the “Autodesk Application Installer” stayed
on screen, 866x539, parented to a gnome-shell proxy window and impossible to
close. `xwininfo` named the owner: `streamer.exe` (pid 303755, still running with
`-g -c file:///…` from the visible pass). Killing that process removed the window
immediately, which confirmed the diagnosis.

Cause: `installStepClient` stops the visible pass via its *wine wrapper*
(`kill "$passPid"`, `pkill -f "$installer"`). The Windows-side `streamer.exe` is a
separate process started by the bootstrap and keeps the window, the session and
`ADPClientService.exe` alive, so the orphan survived every install.

Decision: new `installStopInstallerLeftovers`, called at the end of the client
step and once more at the very end of `installRun` (covers a resumed run whose
earlier attempt was interrupted). It stops `streamer.exe`,
`FusionClientInstaller.exe` and `ADPClientService.exe`, but only processes whose
`/proc/<pid>/environ` carries `WINEPREFIX=<this prefix>` — a second installation
or a running Fusion is never touched. A smoke test spawns two fake
`streamer.exe` processes with different `WINEPREFIX` values and asserts that only
the matching one dies.

Rejected alternatives: killing every `streamer.exe` (would break a concurrent
installation), ending the wineserver at the step's end (drops the `explorer.exe`
and `winedevice.exe` of the same session, but also anything a user has running and
is unnecessary once the streamer is gone), and letting the launcher's session
watchdog handle it (it only runs when Fusion is started, i.e. after the user sees
the orphan).

### Fix: Wine generated a second, misleading Fusion launcher (2026-12-03)

After a clean install the application menu carried two Fusion entries: ours
(`autodesk-fusion-<installId>.desktop`) and `wine-protocol-fusion360.desktop`,
whose name is `NLauncher Application` and whose `Exec` is
`env "WINEPREFIX=…" wine start %u`. Wine's `winemenubuilder.exe` creates it from
`HKCR\fusion360` ("URL Protocol"), because the Fusion launcher registers the
`fusion360://` scheme at start-up. The same builder produced eight Autodesk
file-type handlers (`cam360 f2d f2t f3d f3z fbrd flbr fsch`) and the
`wine/Programs/Autodesk` menu tree.

None of them can start Fusion: they go through `wine start`, not our launcher,
and the name misleads anyone looking for the real entry. Decision: disable the
builder for the prefix with an empty `DllOverrides` value for
`winemenubuilder.exe` (empty means *disabled* in Wine - the same mechanism that
makes a `bcp47langs` empty override crash Fusion) and drop what earlier sessions
created: the protocol file, the eight Autodesk extension handlers and the
Autodesk menu tree. Handlers of unrelated file types are left alone, since they
may belong to other software.

`installOverridesCheck` now also requires `system.menu-integration=winemenubuilder
disabled`, so an existing installation re-runs the overrides step once and is
cleaned up by a plain `install` - no `--reinstall-prefix`, no manual `rm`. A smoke
test creates the stray files plus an unrelated `wine-extension-pdf.desktop` and
asserts that only the Fusion ones disappear.

Rejected alternatives: deleting the files without disabling the builder (it
recreates them whenever a session registers the scheme again), removing
`HKCR\fusion360` from the registry (Fusion re-adds it at every start, and the
scheme may be useful later), and renaming the generated entry (Wine owns it).

### Docs: README split into Installation, Usage and Documentation (2026-12-04)

The README had grown to 1041 lines with no navigation: supported systems,
requirements, commands, deep implementation notes and the legacy uninstall guide
were interleaved. Restructured into four parts - `Installation` (requirements,
download, test), `Usage` (commands, global options, one section per command, exit
codes) and `Documentation` (a linked table of contents plus one topic per
subject), followed by `Future plans`.

Content moved rather than rewritten, with these substantive changes:

- the deep dives under `install` became Documentation topics and are linked from
the option they belong to (`--gpu`, `--firefox`, `--extensions`, `--no-dimmer`,
`--idm-installer`, `--runtime`);
- `--gpu` documentation was nested under "Proton, umu-launcher and Python" and the
`build` section had the dependency section inside it, which left it without a
body; both fixed;
- exit code `70` removed: `notImplemented` is no longer called anywhere, so
nothing raises it. The launcher codes (5, 6) are not installer codes and are
linked instead;
- Requirements gained `pyenv` (build dependency of the CPython fallback), Docker
and the prebuilt-runner glibc constraint, with the three build package groups in
collapsed `<details>` blocks that describe what the installer fetches for the user
rather than listing apt package names;
- the canvas gap table was stale: it still said DXVK lags one frame, which the
`win32u-vulkan-wait-for-present` patch fixed. Now: DXVK is correct *and* draws the
edge highlight, the OpenGL canvas is correct but draws no highlight;
- `Future plans` became checkboxes with partially completed entries split, and
"non-apt distributions are out of scope" moved to the Requirements table;
- `Runtime choices` gained a comparison table of how the three runtimes look in
practice (window frames, canvas lag, edge highlight, panels, modal dimmer), marked
with the caveat that only the `wine-fix` column was measured directly;
- the raw file is now one sentence per line (no hard wrapping at 80 columns), with
list continuations indented to the marker width, so the source diffs cleanly per
sentence.

Upstream reference moved into the intro, `## Project source` removed.

### Fix: `pipefail` turned SIGPIPE into false negatives (2026-12-06)

`doctor` reported `AFI_NO_DIMMER is set but this runtime has no dimmer patch`
while the overlay was demonstrably hidden. The runtime was patched:
`strings winex11.so | grep -c afi_is_dimmer` returned 2. The check itself was
wrong:

```
$ set -o pipefail; strings -a winex11.so | grep -q afi_is_dimmer; echo $?
141                      # grep exited at the first match, strings got SIGPIPE
$ strings -a winex11.so | grep -q afi_is_dimmer; echo $?
0
```

The entrypoint runs with `set -Eeuo pipefail`, so the 141 was reported as
"no support". The smoke test passed because its subshell did not enable
`pipefail` - the test exercised the function, not the environment it runs in.

`patchWineHasDimmerSupport` now counts matches (`grep -c`) instead of using
`grep -q`, and accepts either the function name or the `AFI_NO_DIMMER` literal,
so a stripped build still matches. The same `producer | grep -q` pattern was in
five other places, all rewritten to read the producer's output first and grep a
here-string: `systemAddArchitecture` and the i386 check in `lib/50_deps.sh`,
`installStopInstallerLeftovers`, and - inside the generated launcher - the
`place-holder` ini check and the stale `winedevice` sweep. Each could have
flipped a decision: skipping `dpkg --add-architecture`, not cleaning up a stale
installer, launching Fusion with a placeholder ini, or leaving a wedged process.

The smoke test now runs the dimmer check under `set -Eeuo pipefail` and with a
`winex11.so` that contains only the literal, so both the environment and the
fallback marker are covered.

### Fix: `--no-dimmer` was lost on launcher regeneration (2026-12-06)

Bumping the launcher version regenerated `autodesk_fusion_launcher.sh` on the
next plain `install` - and the new launcher no longer exported
`AFI_NO_DIMMER`, because the flag only existed for the current invocation. The
overlay came back silently and `doctor` switched to "overlay kept".

`--no-dimmer` is therefore stored as `system.dimmer` in the manifest (`hidden`,
or `requested, not supported by the runtime`) and `installWriteLauncher` falls
back to it when neither flag is given. `--dimmer` clears it again and writes a
launcher without the export, so the choice can be reverted; the two flags are
mutually exclusive, like `--offline`/`--refresh`. Two smoke tests cover a
regeneration with only the manifest record and the `--dimmer` reset.

### Feature: `show-changes` renders the manifest (2026-12-06)

The manifest is append-only key/value (`file.<path>=<action>|<hash>`,
`artifact.<path>=created`, `pkg.<name>=installed`, `system.<key>=value`,
`step.<name>=done|<ts>`, `undo.<n>=<action>|args`) and readable only for a
machine. `show-changes` renders it grouped by kind and subgrouped by action
(created/modified/removed, installed/removed), with a one-line static description
per step. It is strictly read-only: no manifest write, no journal entry.

`--with-journal` merges every journal of the installation (oldest first) and
attributes each record to the last step event before it, then adds per-entry
history; it also verifies recorded hashes (`[ok]`/`[changed]`/`[missing]`) and
artifact presence. Without a journal it warns and continues. `--verbose` prints
full ISO timestamps, hashes and the installation directory per group. `--json`
mirrors the text structure.

Output longer than twice the terminal height (50 lines when the height is
unknown) is piped through `$PAGER` (fallback `less -R`); `--json` and non-TTY
output never are, and `--disable-pager` turns it off, as does piping.

Decisions: no alias, no archived manifests (yet), static step descriptions (the
manifest does not link records to steps; only the journal can). `show-changes`
is excluded from the platform banner so its report is the only stdout output.

### Tooling: per-file lint since `-x` hangs on the test file (2026-12-06)

`shellcheck -x -S warning tests/smoke.sh` never finishes with shellcheck 0.8:
that file sources the large modules dozens of times inside subshells, so `-x`
keeps re-parsing them (minutes at 100% CPU). Without `-x` it takes 0.8 s but
reports 30 SC2154/SC2034 findings - the harness pattern "assign globals, then
source the libs in a subshell", which only `-x` can follow.

`tests/lint.sh` therefore runs `bash -n` plus shellcheck per file: `-x` for
the modules and the entrypoint, without `-x` plus `-e SC2154,SC2034` for
`tests/smoke.sh`, each with a 120 s timeout. All 19 files pass in about two
seconds. The script itself is linted too - which immediately caught two
comment lines starting with `# shellcheck`, which the tool parses as a
directive.

Rejected alternatives: dropping the lint entirely (it found real regressions),
linting with `-x` and a timeout (always fails), and upgrading shellcheck (worth
doing, but the per-file script is version-independent and usable in CI).

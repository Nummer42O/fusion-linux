# Autodesk Fusion 360 Installer for Linux — Command Line Options

Reference for every command line option accepted by `autodesk_fusion_installer_x86-64.sh`
(installer version `2.1.5-Alpha`, MIT license, see the script header).

## Synopsis

```bash
./autodesk_fusion_installer_x86-64.sh <OPTION> [INSTALLATION_DIRECTORY] [EXTENSIONS]
```

| Position | Internal variable | Meaning |
|----------|-------------------|---------|
| `$1` | `SELECTED_OPTION` | The action: install, install with the patched Wine build, Proton install, uninstall or build |
| `$2` | `SELECTED_DIRECTORY` | Target installation directory, `--default`, or the build target (`wine-fix` / `proton-fix`) |
| `$3` | `SELECTED_EXTENSIONS` | `--full` or a comma separated list of extension identifiers |
| `$4+` | — | Ignored |

On every invocation the script first runs `check_required_packages` (and, if something is
missing, `install_required_packages`), then the Firefox Snap check, and only afterwards
`check_option "$SELECTED_OPTION"`, which dispatches on the option. Translations
(`download_translations`) exist but are currently disabled (the call is commented out), so
messages are printed in English.

## Option overview

| Option | Position | Short description |
|--------|----------|-------------------|
| `--install` | 1 | Standard installation using the system Wine (`wine` / `wineserver` from `PATH`) |
| `--install-fix` | 1 | Installation using the patched/prebuilt Fusion Wine build in `$HOME/fusion-wine-build` |
| `--proton=VERSION` | 1 | Installation into a Proton prefix, using a Proton build from Steam's `compatibilitytools.d` |
| `--uninstall` | 1 | Remove a complete installation or a single Wine prefix of an installation |
| `--build` | 1 | Build patched Wine or Proton from source; the build target is passed as `$2` |
| `wine-fix` | 2 | Build target for `--build`: patched Wine (`$HOME/fusion-wine-build`) |
| `proton-fix` | 2 | Build target for `--build`: patched GE Proton (`GE-Proton11-Fusion`) |
| `--default` | 2 | Use `$HOME/.autodesk_fusion` as installation directory |
| `--full` | 3 | Download and install all five supported extensions |

## Options

### `--install`

Standard installation with the Wine version provided by the distribution or WineHQ.

```bash
./autodesk_fusion_installer_x86-64.sh --install "$HOME/.autodesk_fusion"
./autodesk_fusion_installer_x86-64.sh --install --default        # same directory
./autodesk_fusion_installer_x86-64.sh --install "$HOME/fusion" --full
```

What it does:

1. Validates `$2` (see [Installation directory validation](#installation-directory-validation)).
2. Uses `SELECTED_DIRECTORY/wineprefixes/default` as Wine prefix (`WINE_PFX`).
3. Disables the GNOME "window not responding" dialog for 30 minutes (GNOME only).
4. Creates the installation data structure; **`rm -rf "$WINE_PFX"` deletes an existing
   `wineprefixes/default` directory**, so re-running `--install` recreates the default prefix.
5. Runs the system checks: Secure Boot, RAM (> 4 GB), GPU driver/VRAM (> 1 GB), free disk
   space (> 10 GB on the partition of the installation directory).
6. Downloads all required files (skipping files that exist and are younger than 7 days).
7. Calls `check_and_install_wine`: if Wine is missing or older than **11.1**, Wine is installed
   or upgraded for the detected distribution.
8. Initialises the prefix with `wineboot --init`, applies `winetricks sandbox`, installs the
   winetricks packages (`atmlib gdiplus corefonts cjkfonts dotnet20 dotnet48 msxml4 msxml6
   vcrun2022 fontsmooth=rgb winhttp win10`, then `cjkfonts` again and `win11`), applies the
   registry overrides, installs the Microsoft Edge WebView2 Runtime, optionally installs DXVK
   and runs the Fusion admin installer (`FusionClientInstaller.exe --quiet`, 9 min + 1 min).
9. Links `DeviceSettingsProvider.dll`, patches `siappdll.dll`, installs the selected extensions,
   creates the desktop shortcuts, writes the logs and starts Fusion.

Notes:

- The prefix is created from scratch on every run; user data inside the default prefix is lost.
- The Wine prefix is a sandbox (`winetricks sandbox`), so the installer symlinks
  `SELECTED_DIRECTORY/downloads` to `drive_c/users/$USER/Downloads`.
- Requires the second argument; without it the directory validation fails and the script exits
  with status 1.

### `--install-fix`

Installation with the patched/prebuilt Wine build that is maintained for Autodesk Fusion. The
upstream README calls this runtime the "Wine Z-window fix runtime" and uses
`--install-fix --default` as the recommended installation command.

```bash
./autodesk_fusion_installer_x86-64.sh --install-fix "$HOME/.autodesk_fusion"
```

What it does:

1. Behaves like `--install` (same directory validation, same prefix
   `SELECTED_DIRECTORY/wineprefixes/default`, same checks, downloads, winetricks setup and
   post-installation steps).
2. When `$HOME/fusion-wine-build/bin/wine` is **not** executable, `download_files` downloads
   `fusion-wine-build.tar.gz` into `SELECTED_DIRECTORY/downloads/`, removes
   `$HOME/fusion-wine-build` and extracts the archive with `tar -xf ... -C "$HOME"`, i.e. the
   archive must contain the `fusion-wine-build/` directory.
3. Instead of `wine` / `wineserver` from `PATH`, the installation uses
   `$HOME/fusion-wine-build/bin/wine` and `$HOME/fusion-wine-build/bin/wineserver`, and runs
   `$HOME/fusion-wine-build/bin/wineboot --init` to initialise the prefix.
4. `check_and_install_wine` still runs first (it determines `WINE_VERSION` and installs a system
   Wine when none is present), but the installation itself is done with the custom build.

Notes:

- The patched build is not downloaded again if `$HOME/fusion-wine-build/bin/wine` already
  exists.
- The desktop entry for the identity manager is generated with `WINEPREFIX` and `WINESERVER`
  pointing to the custom build.

### `--proton=VERSION`

Installation into a Proton prefix using a Proton build that is installed in Steam's
`compatibilitytools.d` directory.

```bash
./autodesk_fusion_installer_x86-64.sh --proton=GE-Proton9-20 "$HOME/.autodesk_fusion"
./autodesk_fusion_installer_x86-64.sh --proton=GE-Proton11-Fusion --default
```

What it does:

1. `VERSION` is everything after `--proton=`. It must be the directory name of a Proton build
   inside `$STEAM_DIRECTORY/compatibilitytools.d` (for example `GE-Proton9-20`).
2. Uses `SELECTED_DIRECTORY/protonprefix` as `STEAM_COMPAT_DATA_PATH` and
   `SELECTED_DIRECTORY/protonprefix/pfx` as Wine prefix (`WINE_PFX`).
3. Downloads all files, and if `VERSION` equals the patched build name
   `GE-Proton11-Fusion` and `$PROTON_DIRECTORY/proton` is not executable, downloads
   `GE-Proton11-Fusion.tar.gz` and extracts it into `$STEAM_COMPAT_DIR` (after deleting the
   existing `$PROTON_DIRECTORY`).
4. Runs `check_steam_proton`: aborts with status 1 when the Steam directory or the selected
   Proton build directory does not exist.
5. `check_and_install_wine` runs as well, but only to have a system Wine available; the prefix
   itself is initialised with `proton run wineboot --init` using
   `STEAM_COMPAT_CLIENT_INSTALL_PATH` and `STEAM_COMPAT_DATA_PATH`.
6. If Steam is not running, the installer starts it silently in the background
   (`systemd-run --user --scope steam -silent`, fallback `setsid steam -silent`), because Proton
   requires a running Steam client.
7. `USER` is set to `steamuser` for this installation; Wine is taken from
   `$PROTON_DIRECTORY/files/bin/wine`, `wineserver` from
   `$PROTON_DIRECTORY/files/bin/wineserver`.
8. Steps 8 and 9 of `--install` (winetricks, WebView2, DXVK, Fusion installer, extensions,
   shortcuts, logs, start) run unchanged.

Notes:

- A bare `--proton` is **not** a valid option (it does not match `--proton=*`); always pass
  `--proton=VERSION`. The error text mentions `--proton`, but only the `=` form is accepted.
- `--proton=VERSION` must not be combined with `--install` / `--install-fix`; exactly one
  action is evaluated.
- Steam must be installed in one of `~/.local/share/Steam`, `~/.steam/steam`, `~/.steam/root`
  or `~/.steam/debian-installation`.

### `--uninstall`

Removes a complete Autodesk Fusion installation or a single Wine prefix of an installation.

```bash
./autodesk_fusion_installer_x86-64.sh --uninstall
./autodesk_fusion_installer_x86-64.sh --uninstall "$HOME/.autodesk_fusion"
```

What it does:

1. Clears the screen and reads `$HOME/.local/share/applications/wine/Programs/Autodesk/installs.log`.
   If the file is missing or empty, the script exits with status 1.
2. Builds a sorted, de-duplicated list of installation paths from `installs.log`.
3. If `$2` is set, it is compared with the entries. An exact match is selected automatically;
   if it does not match, the selection is discarded and the interactive menu is shown.
4. Without a selection, all installations are listed (missing directories are marked). The user
   selects with a **single key press** (`read -n 1`), so only entries `1` to `9` can be chosen.
   `q`/`Q` cancels with exit status 0, any other non-numeric or out-of-range input exits with
   status 1.
5. If the selected directory no longer exists, its entry is removed from `installs.log` and the
   script exits with status 1.
6. After a `y`/`Y` confirmation the user chooses:
   - `1` — remove the whole installation: `rm -rf "$SELECTED_DIRECTORY"`, delete the matching
     desktop shortcut directories (`delete_desktop_files` compares the first line of each
     `location.log` with the installation path) and remove the entry from `installs.log`.
   - `2` — remove one Wine prefix: lists every directory in
     `SELECTED_DIRECTORY/wineprefixes/`, accepts the line number or `exit`, and deletes
     `SELECTED_DIRECTORY/wineprefixes/<selected>`.
7. `--uninstall` does not uninstall the Wine/Proton runtime, the winetricks downloads, package
   dependencies or the Fusion client itself outside the selected prefix.

Notes:

- `delete_desktop_files` exits with status 1 when no desktop directory references the removed
  installation.
- The entry in `installs.log` is only removed for the full uninstall (option `1`) or when the
  directory was already missing, not when a single Wine prefix is deleted.
- `--default` is applied before `check_option`, so it can also be used as an exact-match
  shortcut for the default installation path.

### `--build` with `wine-fix` or `proton-fix`

Builds the patched Wine or Proton runtime from source. The build target is the **second**
argument, not part of the option.

```bash
./autodesk_fusion_installer_x86-64.sh --build wine-fix
./autodesk_fusion_installer_x86-64.sh --build proton-fix
```

Common behaviour:

1. Runs `check_and_install_wine` first. This ensures a system Wine is present and sets
   `WINE_VERSION` (used as the Wine source branch).
2. Only `wine-fix` and `proton-fix` are accepted as `$2`. Any other target prints
   "Invalid build option! Please use --build wine …" and exits with status 1 (the message says
   `--build wine`, but `wine-fix` is the accepted value).
3. `check_required_packages` additionally requires the build dependency tool
   (`apt build-dep`, `dnf builddep` or `yum-builddep`), `ccache` and `docker`. A missing
   `docker` terminates the installer with status 1, even though the build scripts themselves do
   not invoke docker.
4. The patch `files/setup/data/wine-captionless-popups.patch` is downloaded to
   `/tmp/wine-captionless-popups.patch` by both targets.

`wine-fix` details:

1. Removes `$HOME/fusion-wine-build` and the downloaded patch file.
2. Clones Wine (`--depth=1 --branch "wine-$WINE_VERSION"`) from
   `https://gitlab.winehq.org/wine/wine.git` into `$HOME/fusion-wine-source`, unless that
   directory already exists.
3. Applies the patch with `patch -p1`. A dry run decides between applying, skipping (patch
   already applied, detected with `patch -R -p1 --dry-run`) and aborting with status 1 when the
   patch does not match the source tree.
4. Configures with `ccache`, `--enable-archs=i386,x86_64 --disable-tests`, then
   `make -j$(nproc)` and `make install` into `$HOME/fusion-wine-build`.
5. Asks whether the source directory `$HOME/fusion-wine-source` should be deleted.

`proton-fix` details:

1. Downloads the patch, clones `https://github.com/GloriousEggroll/proton-ge-custom`
   (with submodules) into `$HOME/fusion-proton-source`, unless it already exists.
2. Runs `./patches/protonprep-valve-staging.sh`, then applies the patch inside
   `$HOME/fusion-proton-source/wine` (same dry-run/apply/skip logic as `wine-fix`).
3. Builds in `$HOME/fusion-proton-build` with
   `configure.sh --build-name=GE-Proton11-Fusion` and `make -j$(nproc) redist`.
4. If `$STEAM_COMPAT_DIR` exists, the resulting `GE-Proton11-Fusion.tar.gz` is extracted into
   it (an existing `GE-Proton11-Fusion` directory is deleted first). Otherwise the build
   directory is kept and a warning is printed.
5. Asks whether the build directory and the source directory should be deleted.

Notes:

- Both builds can take a long time (Wine about 15–30 minutes, Proton up to about two hours on
  slow machines).
- `--build` does not accept `--default` or `--full`; both positions are interpreted as the build
  target or ignored.
- The patched build can afterwards be used with `--install-fix` (Wine) or
  `--proton=GE-Proton11-Fusion` (Proton).

### `--default` (second argument)

Replaces the installation directory with `$HOME/.autodesk_fusion`.

```bash
./autodesk_fusion_installer_x86-64.sh --install --default
./autodesk_fusion_installer_x86-64.sh --install-fix --default
./autodesk_fusion_installer_x86-64.sh --proton=GE-Proton9-20 --default
```

- Processed during initialisation, before the directory validation and before `check_option`.
- Only meaningful for the install options and as an exact-match shortcut for `--uninstall`.
- Equivalent to passing `"$HOME/.autodesk_fusion"` as `$2`.

### `--full` (third argument)

Downloads and installs all supported extensions.

```bash
./autodesk_fusion_installer_x86-64.sh --install --default --full
```

- Replaces `$3` with the comma separated list
  `CzechlocalizationforF360,HP3DPrintersforAutodesk®Fusion®,MarkforgedforAutodesk®Fusion®,OctoPrintforAutodesk®Fusion360™,UltimakerDigitalFactoryforAutodeskFusion360™`.
- Sets `DOWNLOAD_EXTENSIONS=1`, which makes `download_files` call `download_extensions_files`
  and download all five extension packages.
- Without `--full`, extension names passed as `$3` are matched and installed, but the extension
  files are **not** downloaded, because `DOWNLOAD_EXTENSIONS` stays `0`. A custom list is
  therefore only useful when the files already exist in
  `SELECTED_DIRECTORY/downloads/extensions/`.

## Extension identifiers (`$3`)

Extensions are selected by name; `wine_autodesk_fusion_install_extensions` checks each name with
a substring match (`[[ "$SELECTED_EXTENSIONS" == *"<name>"* ]]`), so a comma separated list
works. The characters `®` and `™` are part of the identifiers and must match exactly.

| Identifier | Package file | Type / source |
|------------|--------------|---------------|
| `CzechlocalizationforF360` | `Ceska_lokalizace_pro_Autodesk_Fusion.exe` | EXE, cadstudio.cz |
| `HP3DPrintersforAutodesk®Fusion®` | `HP_3DPrinters_for_Fusion360-win64.msi` | MSI, project repository |
| `MarkforgedforAutodesk®Fusion®` | `Markforged_for_Fusion360-win64.msi` | MSI, project repository |
| `OctoPrintforAutodesk®Fusion360™` | `OctoPrint_for_Fusion360-win64.msi` | MSI, project repository |
| `UltimakerDigitalFactoryforAutodeskFusion360™` | `Ultimaker_Digital_Factory-win64.msi` | MSI, project repository |

Example with a custom list:

```bash
./autodesk_fusion_installer_x86-64.sh --install --default \
  "CzechlocalizationforF360,OctoPrintforAutodesk®Fusion360™"
```

MSI packages are installed with `wine msiexec /i <file> /quiet`; the Czech localisation EXE is
started directly with Wine.

## Installation directory validation

The validation runs for `--install`, `--install-fix` and `--proton=*` (not for `--uninstall`
or `--build`) and rejects:

- an empty `$2`,
- a path that does not consist of at least two path segments (the test is `/*/*`), e.g. `/foo`,
- `$HOME` itself (with or without a trailing slash).

A rejected directory prints an error and exits with status 1. The message asks for a path
"inside your home directory", but the actual test only requires an absolute path with two
segments and not exactly `$HOME` — `/opt/fusion` passes the check.

## Prompts, exit codes and error handling

Interactive prompts:

| Prompt | Function | Effect |
|--------|----------|--------|
| "Are you sure you want to continue with the installation? [y/N]" | `check_ram` / `check_gpu_vram` | `y`/`Y` continues, anything else exits with status 0 |
| "Multiple GPUs detected … Enter your choice (1 or 2)" | `check_gpu_driver` | `1` = NVIDIA with DXVK, `2` = OpenGL, anything else = OpenGL |
| "Enter your choice (1 or 2)" | `check_and_install_wine` (Fedora 43 / Nobara) | `1` = WineHQ repository, `2` = openSUSE Wine OBS repository |
| "Do you want to uninstall the Snap version of Firefox and install the DEB version? (y/n)" | `check_install_firefox_deb` | `y`/`Y` removes the Snap package and installs Mozilla's DEB build |
| Installation selection (single key), uninstall confirmation, uninstall option `1` or `2`, Wine prefix number or `exit` | `check_option --uninstall` | see `--uninstall` above |
| "Delete source directory …? [y/N]", "Delete build directory …? [y/N]" | `build_patched_wine` / `build_patched_proton` | `y`/`Y` deletes the directory, anything else keeps it |

Exit status:

- `0` — action finished, or the user cancelled a confirmation prompt.
- `1` — invalid option, invalid installation directory, unsupported distribution in
  `install_required_packages`, missing `mokutil`, undetectable VRAM, low disk space,
  missing/empty `installs.log`, invalid uninstall selection, no desktop files found during
  uninstall, a failed build patch download, or missing `docker` for `--build`.

Download and Wine command failures are mostly not handled explicitly (`curl`, `winetricks`,
`wine` return codes are not checked), so those failures do not necessarily change the exit
status.

## Prerequisite checks and package installation

Every invocation calls `check_required_packages`. It detects the distribution from
`/etc/*-release` (`DISTRO`, `VERSION`, `DISTRO_VERSION`, `MAJOR`, `MINOR`) and checks a list of
commands:

| Command | Check | Purpose |
|---------|-------|---------|
| `curl`, `wget` | `command -v` | downloads |
| `lsb_release` | `command -v` | distribution detection for Wine setup |
| `glxinfo` | `command -v` | GPU/VRAM detection |
| `pkexec` | `command -v` | privileged steps on some distributions |
| `awk`, `bc` | `command -v` | RAM/VRAM/disk calculations |
| `7z`, `cabextract` | `7z`, `cabextract --version` | winetricks extraction |
| `wbinfo` | `wbinfo --version` | Samba/Winbind tools |
| `systemctl` | `systemctl is-active --quiet spacenavd` | 3D mouse driver — **optional**, never added to the missing list |
| `xrandr` | `xrandr --version` | monitor resolution |
| `mokutil` | `command -v` | Secure Boot status |
| `xdg-open`, `xdg-mime` | `command -v`, `--version` | desktop integration |
| `update-desktop-database` | `--version` | desktop database refresh |
| `qtpaths` | `command -v` | only on Arch, CachyOS, Manjaro, EndeavourOS |
| `wine-build-dependency` | `apt build-dep` / `dnf builddep` / `yum-builddep` availability and installed state | only for `--build` |
| `ccache` | `ccache --version` | only for `--build` |
| `docker` | `docker --version` | only for `--build`, exits with status 1 when missing |

Missing commands are collected in `MISSING_COMMANDS`, then `install_required_packages` installs
the packages with the distribution's package manager:

| Distribution family (detected) | Package manager |
|--------------------------------|-----------------|
| Arch Linux, Manjaro, EndeavourOS, CachyOS | `sudo pacman -S … --noconfirm` |
| Debian, Ubuntu, Linux Mint, Pop!_OS, Zorin OS | `sudo apt install -y …` (Ubuntu ≥ 25.04 uses `polkitd`, older releases `policykit-1`) |
| Fedora, Nobara | `sudo dnf install -y …` |
| Gentoo | `sudo emerge -q …` |
| NixOS | `sudo nix-env -iA …` |
| openSUSE | `sudo zypper install -y …` |
| RHEL, AlmaLinux, Rocky Linux | `dnf` or `yum` |
| Solus | `sudo eopkg -y install …` |
| Void Linux | `sudo xbps-install -Sy …` |
| anything else | error message and exit with status 1 |

For `--build`, the package installation additionally enables `deb-src` (Debian/Ubuntu),
installs `ccache`/`dnf-plugins-core`/`yum-utils` and the Wine build dependencies
(`apt build-dep wine`, `dnf builddep wine`, `yum-builddep wine`). The `spacenavd` service is
enabled and started where the distribution supports it.

After the package check, `get_firefox_version` reads the Firefox version and
`check_install_firefox_deb` offers to replace a Snap Firefox with the Mozilla DEB build. This
runs for every option, including `--uninstall` and `--build`.

## Environment, detected paths and generated files

Paths computed at startup:

| Variable | Value |
|----------|-------|
| `STEAM_DIRECTORY` | first existing directory of `~/.local/share/Steam`, `~/.steam/steam`, `~/.steam/root`, `~/.steam/debian-installation` |
| `STEAM_COMPAT_DIR` | `$STEAM_DIRECTORY/compatibilitytools.d` |
| `DESKTOP_DIRECTORY` | `$HOME/.local/share/applications` |
| `FUSION_DESKTOP_DIRECTORY` | `$DESKTOP_DIRECTORY/wine/Programs/Autodesk` |
| `WINE_BUILD_DIR` | `$HOME/fusion-wine-build` |
| `PROTON_BUILD_NAME` | `GE-Proton11-Fusion` |
| `WINE_PFX` | `DIR/wineprefixes/default` for `--install`/`--install-fix`, `DIR/protonprefix/pfx` for `--proton=…` |

Exported or overridden during the installation:

- `WINEPREFIX`, `WINE`, `WINESERVER`
- `STEAM_COMPAT_CLIENT_INSTALL_PATH`, `STEAM_COMPAT_DATA_PATH` (Proton only)
- `USER=steamuser` (Proton only; otherwise the normal login name is used)
- `XDG_CURRENT_DESKTOP` is read to decide whether the GNOME timeout tweak is applied.

Installation directory layout created by `create_data_structure`:

```text
$SELECTED_DIRECTORY/
├── bin/                      winetricks, swap_desktop_files.sh,
│                             autodesk_fusion_launcher.sh, fix-navbar-flicker.sh
├── downloads/
│   ├── FusionClientInstaller.exe
│   ├── MicrosoftEdgeWebView2RuntimeInstallerX64.exe
│   ├── siappdll.dll
│   ├── extensions/           only with --full (five extension packages)
│   ├── DXVK/DXVK.reg         only when DXVK is selected
│   └── DXVK|OpenGL/NMachineSpecificOptions.xml
├── logs/                     see table below
├── .desktop/                 Autodesk Fusion.desktop, adskidmgr-opener.desktop
├── resources/
│   ├── graphics/autodesk_fusion.svg
│   └── styles/
├── wineprefixes/default/     --install and --install-fix
└── protonprefix/pfx/         --proton=VERSION
```

Desktop integration and bookkeeping:

```text
$HOME/.local/share/applications/wine/Programs/Autodesk/
├── installs.log                      all installation directories, one per line
└── <N>/                              1, 2, 3 … (lowest free number)
    ├── location.log                  installation directory (read-only, chmod 444)
    ├── Autodesk Fusion.desktop       launcher, chmod 444
    └── adskidmgr-opener.desktop      handles x-scheme-handler/adskidmgr, chmod 444
```

Existing numbered directories keep their number; their `.desktop` files are renamed to `.bak`
and a new number is used for the new installation. The identity-manager desktop entry receives
a runtime-specific `Exec` line (system Wine, patched Wine or Proton),
`update-desktop-database` is called and
`xdg-mime default adskidmgr-opener.desktop x-scheme-handler/adskidmgr` registers the URL
handler.

Log files inside `$SELECTED_DIRECTORY/logs/`:

| File | Content |
|------|---------|
| `winetricks_sandbox.log` | winetricks sandbox output |
| `winetricks_dotnet48.log` | main winetricks package installation |
| `winetricks_cjkfonts_2.log` | second cjkfonts run |
| `winetricks_win11.log` | Windows version reset |
| `WebView2_install.log` | WebView2 runtime installation |
| `FusionClientInstaller_1.log`, `FusionClientInstaller_2.log` | Fusion client installer runs |
| `wineprefixes.log` | GPU driver, installation directory, prefix and runtime type |

## Downloads

All downloads use `curl -L`; `download_file` skips a file that exists and is younger than
seven days and re-downloads files older than seven days.

| File | Source |
|------|--------|
| `winetricks` | Winetricks master script on GitHub |
| `FusionClientInstaller.exe` | Autodesk `Fusion Admin Install.exe` |
| `MicrosoftEdgeWebView2RuntimeInstallerX64.exe` | Microsoft WebView2 bootstrapper link |
| `siappdll.dll` | project repository (`files/extras/patched-dlls`) |
| `DXVK.reg`, `NMachineSpecificOptions.xml` | project repository (`files/setup/resource/video_driver`) |
| `autodesk_fusion.svg`, `Autodesk Fusion.desktop`, `adskidmgr-opener.desktop` | project repository |
| `swap_desktop_files.sh`, `autodesk_fusion_launcher.sh`, `fix-navbar-flicker.sh` | project repository |
| extension packages | cadstudio.cz and project repository (`files/extensions`) |
| `fusion-wine-build.tar.gz` | prebuilt patched Wine release (only for `--install-fix` when no build exists) |
| `GE-Proton11-Fusion.tar.gz` | prebuilt patched Proton release (only for `--proton=GE-Proton11-Fusion` when not installed) |
| `wine-captionless-popups.patch` | project repository (used by `--build`) |

## Known limitations and quirks

- Translations are not active: `download_translations` is never called (the call is commented
  out at the end of the script), so `gettext` returns the English strings.
- A custom `$3` extension list installs the named extensions but does not download them; only
  `--full` sets `DOWNLOAD_EXTENSIONS=1`.
- A bare `--proton` is rejected; use `--proton=VERSION`.
- `--build` requires `docker` even though the build does not use it, and its error message
  mentions `--build wine` instead of `wine-fix`.
- `check_and_install_wine` only prints an error for an unsupported distribution and does not
  exit, so later steps can fail with a less clear message.
- `install_required_packages` prints `Missing package: ${cmd}` using the loop variable from the
  last iteration, which is not necessarily one of the missing commands.
- The installation directory check is weaker than its error message suggests: any absolute path
  with at least two segments is accepted.
- Re-running `--install` or `--install-fix` deletes and recreates the existing
  `wineprefixes/default` prefix.
- The uninstall installation selection reads a single key, so installations numbered 10 and
  above cannot be selected interactively (pass the path as `$2` instead).
- Downloads are not checksum-verified and `curl` failures are not evaluated.

## Source and provenance

- Upstream project: <https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux>
- Documented script: `files/setup/autodesk_fusion_installer_x86-64.sh` on branch `main`.
- Verified against upstream commit `53b02038548f01a6e0a1fa2def0a9b545f1561c1` (2026-06-20,
  pull request #692). The upstream file is byte-identical to the copy in this workspace
  (MD5 `bc72f0663d5012fc1c7139a1be5f1e5e`).
- The upstream README examples use `--install-fix --default`, `--install --default`,
  `--install --default --full`, `--proton=GE-Proton10-32`, `--build wine-fix`,
  `--build proton-fix` and `--uninstall`. All of them correspond to the options documented
  above.
- Two README statements do not match the script: the README mentions `GE-Proton10-Fusion`
  (this script expects and downloads `GE-Proton11-Fusion`), and it lists Wine 6.23+ as
  sufficient (the script only reuses an existing Wine when it is at least 11.1). This document
  follows the script.
- The repository also contains a separate development-branch installer at
  `files/builds/dev-branch/autodesk_fusion_installer_x86-64.sh`. It has a different interface
  (`--install`, `--install-extension`, `--uninstall`; the second argument selects the driver,
  e.g. `--dxvk`; the installation directory is fixed to
  `$HOME/.autodesk/autodesk_fusion`) and is **not** covered by this document.

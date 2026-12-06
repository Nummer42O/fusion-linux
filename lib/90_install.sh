# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Fusion installation pipeline.
#

readonly afiPrebuiltWineUrl="https://github.com/Lolig4/Autodesk-Fusion-360-for-Linux/releases/download/Version_3/fusion-wine-build.tar.gz"
readonly afiPrebuiltWineSha256="9fdce4df30d59bae6ba74568acb9299b0d56ca901a65925c3b5ed6cde26d9394"
# The prebuilt runner is linked against GLIBC_2.38 (Ubuntu 24.04 and newer);
# older distributions must build the runtime locally.
readonly afiPrebuiltWineMinGlibc="2.38"
readonly afiPrebuiltProtonUrl="https://github.com/Lolig4/Autodesk-Fusion-360-for-Linux/releases/download/Pre_Build_Wine%2FProton_01.06.26/GE-Proton11-Fusion.tar.gz"

gpuDriver="OpenGL"
wineBin=""
wineServerBin=""
wineBootBin=""
winetricksBin=""
winePfx=""
wineDownloadsDir=""
wineUser=""
protonDirectory=""
protonPrefixDirectory=""
protonUmu=0
steamClientPath=""
steamDirectory=""

function installCheckDisk {
    local checkDir="$afiInstallDir"
    local freeKb

    while [[ ! -d "$checkDir" && "$checkDir" != "/" ]]; do
        checkDir="$(dirname -- "$checkDir")"
    done

    freeKb="$(df -Pk "$checkDir" 2>/dev/null | awk 'NR == 2 { print $4 }')"
    [[ -n "$freeKb" ]] \
        || die "Could not read free disk space for $checkDir." "$afiExitError"

    if ((freeKb < 10 * 1024 * 1024)); then
        die "At least 10 GB of free disk space is required." \
            "$afiExitError" \
            "Free up space or choose another installation directory."
    fi
}

# Reports the preferred GPU vendor for lspci-style lines on stdin. A hybrid
# laptop lists its integrated GPU first, so taking the first match would pick the
# iGPU; NVIDIA and AMD are preferred over Intel, in that order.
function installGpuVendorFromList {
    local line
    local nvidia=0 amd=0 intel=0

    while IFS= read -r line; do
        case "$line" in
            *NVIDIA*) nvidia=1 ;;
            *AMD*|*ATI*) [ "$amd" -eq 1 ] || amd=1 ;;
            *Intel*) [ "$intel" -eq 1 ] || intel=1 ;;
        esac
    done

    if ((nvidia == 1)); then
        printf 'NVIDIA'
    elif ((amd == 1)); then
        printf 'AMD'
    elif ((intel == 1)); then
        printf 'Intel'
    fi
}

function installDetectGpuVendor {
    command -v lspci >/dev/null 2>&1 || return 1
    lspci 2>/dev/null | grep -E 'VGA|3D|Display' | installGpuVendorFromList
}

function installResolveGpu {
    local vendor="${optGpu:-auto}"

    if [[ "$vendor" == "auto" ]]; then
        vendor="$(installDetectGpuVendor || true)"
    fi

    case "$vendor" in
        nvidia|NVIDIA|amd|AMD) gpuDriver="DXVK" ;;
        intel|Intel) gpuDriver="OpenGL" ;;
        *) gpuDriver="OpenGL" ;;
    esac

    summaryAddNote "GPU driver selection: $gpuDriver${vendor:+ ($vendor)}"
    stateRecordSystem "gpu" "$gpuDriver"
}

function installFindSteamDir {
    local candidate

    if [[ -n "${optSteamDir:-}" && -d "$optSteamDir" ]]; then
        printf '%s' "$optSteamDir"
        return 0
    fi

    for candidate in \
        "$HOME/.local/share/Steam" \
        "$HOME/.steam/steam" \
        "$HOME/.steam/root" \
        "$HOME/.steam/debian-installation"; do
        if [[ -d "$candidate/steamapps" || -f "$candidate/config/loginusers.vdf" ]]; then
            printf '%s' "$candidate"
            return 0
        fi
    done

    return 1
}

function installRuntimeDownloadPrompt {
    local description="$1"

    ((optYes == 1)) && return 0

    if ! askYesNo "$description" "yes"; then
        die "The runtime download was declined." "$afiExitError" \
            "Use --runtime-source=build or install the runtime manually."
    fi
}

# Reports whether the host glibc satisfies the prebuilt runtime. Compares the
# version reported by ldd numerically (2.38 > 2.9, which string sorting gets
# wrong).
function installGlibcAtLeast {
    local want="$1"
    local have

    have="$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{ print $2 }')"
    [[ -n "$have" ]] || return 1
    [[ "$(printf '%s\n%s\n' "$want" "$have" | sort -V | tail -n1)" == "$have" ]]
}

# Stages Wine's Gecko addon in the runtime's share/wine/gecko/ directory. Wine
# installs it from there instead of interrupting the installation with a download
# prompt, and the Fusion streamer's HTML view needs it (its absence crashed
# nujsbridgepythonextension10.pyd in earlier runs).
function installStageWineGecko {
    local targetDir="$afiWineBuildDir/share/wine/gecko"
    local target="$targetDir/$afiWineGeckoName"

    [[ -f "$target" ]] && return 0

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would stage Wine Gecko in $targetDir"
        return 0
    fi

    downloadFetch "$afiWineGeckoName" "$afiWineGeckoUrl" \
        "$afiDownloadDir" "$afiWineGeckoSha256"
    ensureDir "$targetDir"
    cp -f -- "$afiDownloadDir/$afiWineGeckoName" "$target" \
        || die "Could not stage Wine Gecko in $targetDir" "$afiExitError"

    stateRecordSystem "gecko" "staged Wine Gecko in $targetDir"
    logSuccess "Wine Gecko staged (Wine will not prompt for it)"
}

function installResolveWineFixRuntime {
    local archive="$afiDownloadDir/fusion-wine-build.tar.gz"

    if [[ -x "$afiWineBuildDir/bin/wine" ]]; then
        wineBin="$afiWineBuildDir/bin/wine"
        wineServerBin="$afiWineBuildDir/bin/wineserver"
        wineBootBin="$afiWineBuildDir/bin/wineboot"
        installStageWineGecko
        stateRecordArtifact "$afiWineBuildDir/bin/wine"
        return 0
    fi

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would prepare patched Wine runtime"
        installStageWineGecko
        wineBin="$afiWineBuildDir/bin/wine"
        wineServerBin="$afiWineBuildDir/bin/wineserver"
        wineBootBin="$afiWineBuildDir/bin/wineboot"
        return 0
    fi

    case "$optRuntimeSource" in
        build)
            buildWine
            ;;
        auto)
            if installGlibcAtLeast "$afiPrebuiltWineMinGlibc"; then
                installRuntimeDownloadPrompt \
                    "Download the prebuilt patched Wine runtime?"
                downloadFetch "fusion-wine-build.tar.gz" "$afiPrebuiltWineUrl" \
                    "$afiDownloadDir" "$afiPrebuiltWineSha256"
                rm -rf -- "$afiWineBuildDir"
                if ! tar -xf "$archive" -C "$afiWorkDir"; then
                    die "Could not extract the patched Wine runtime." "$afiExitError"
                fi
            else
                logInfo "Host glibc is older than $afiPrebuiltWineMinGlibc; building patched Wine instead of downloading it."
                buildWine
            fi
            ;;
        prebuilt)
            installGlibcAtLeast "$afiPrebuiltWineMinGlibc" \
                || die "The prebuilt Wine runtime needs glibc $afiPrebuiltWineMinGlibc or newer." \
                    "$afiExitError" \
                    "Use --runtime-source build to compile it for this system."
            installRuntimeDownloadPrompt \
                "Download the prebuilt patched Wine runtime?"
            downloadFetch "fusion-wine-build.tar.gz" "$afiPrebuiltWineUrl" \
                "$afiDownloadDir" "$afiPrebuiltWineSha256"
            rm -rf -- "$afiWineBuildDir"
            if ! tar -xf "$archive" -C "$afiWorkDir"; then
                die "Could not extract the patched Wine runtime." "$afiExitError"
            fi
            ;;
        *)
            die "Invalid runtime source: $optRuntimeSource" "$afiExitUsage"
            ;;
    esac

    if [[ ! -x "$afiWineBuildDir/bin/wine" ]]; then
        die "Patched Wine runtime is missing after preparation." "$afiExitError"
    fi

    wineBin="$afiWineBuildDir/bin/wine"
    wineServerBin="$afiWineBuildDir/bin/wineserver"
    wineBootBin="$afiWineBuildDir/bin/wineboot"
    installStageWineGecko
    stateRecordArtifact "$afiWineBuildDir/bin/wine"
}

function installResolveProtonRuntime {
    local archive="$afiDownloadDir/${optProtonVersion}.tar.gz"
    local tarFile="$afiProtonBuildDir/${optProtonVersion}.tar.gz"
    local targetRuntime

    protonDirectory="$afiRuntimeDir/$optProtonVersion"
    protonPrefixDirectory="$afiInstallDir/protonprefix"
    winePfx="$protonPrefixDirectory/pfx"
    wineUser="steamuser"
    protonUmu=1
    umuResolvePaths

    steamDirectory="$(installFindSteamDir || true)"
    summaryAddNote \
        "Proton runs through umu-launcher; a Steam installation is not required."

    if [[ -x "$protonDirectory/files/bin/wine" ]]; then
        stateRecordArtifact "$protonDirectory"
    elif ((optDryRun == 1)); then
        logInfo "[dry-run] would prepare Proton $optProtonVersion runtime"
    else
        case "$optRuntimeSource" in
            build)
                buildProton
                ;;
            prebuilt|auto)
                if [[ "$optProtonVersion" != "$afiDefaultProtonVersion" ]]; then
                    die "No prebuilt archive is configured for $optProtonVersion." \
                        "$afiExitUnsupported" \
                        "Use --runtime-source=build or install that Proton build manually."
                fi
                installRuntimeDownloadPrompt \
                    "Download the prebuilt Proton $optProtonVersion runtime?"
                downloadFetch "${optProtonVersion}.tar.gz" "$afiPrebuiltProtonUrl"
                ;;
            *)
                die "Invalid runtime source: $optRuntimeSource" "$afiExitUsage"
                ;;
        esac

        if [[ "$optRuntimeSource" == "build" ]]; then
            [[ -f "$tarFile" ]] \
                || die "Proton build archive is missing: $tarFile" "$afiExitError"
            ensureDir "$afiRuntimeDir"
            rm -rf -- "$protonDirectory"
            tar -xf "$tarFile" -C "$afiRuntimeDir" \
                || die "Could not extract the Proton build." "$afiExitError"
        elif [[ -f "$archive" ]]; then
            ensureDir "$afiRuntimeDir"
            rm -rf -- "$protonDirectory"
            tar -xf "$archive" -C "$afiRuntimeDir" \
                || die "Could not extract the Proton runtime." "$afiExitError"
        fi
    fi

    if ((optDryRun == 0)) && [[ ! -x "$protonDirectory/files/bin/wine" ]]; then
        die "Proton runtime is missing after preparation: $protonDirectory" \
            "$afiExitError"
    fi

    wineBin="$protonDirectory/files/bin/wine"
    wineServerBin="$protonDirectory/files/bin/wineserver"

    if ((optInstallToSteam == 1)); then
        if [[ -n "$steamDirectory" && -d "$steamDirectory/compatibilitytools.d" ]]; then
            targetRuntime="$steamDirectory/compatibilitytools.d/$optProtonVersion"
            rm -rf -- "$targetRuntime"
            cp -a -- "$protonDirectory" "$targetRuntime" \
                || die "Could not install Proton into Steam." "$afiExitError"
            stateRecordArtifact "$targetRuntime"
            stateRecordSystem "steam" "installed Proton $optProtonVersion"
        else
            logWarn "Skipping Steam installation: no real compatibilitytools.d found."
        fi
    fi

    stateRecordArtifact "$protonDirectory"
}

function installResolveRuntime {
    case "${optRuntime:-wine}" in
        wine)
            if ((optDryRun == 0)); then
                command -v wine >/dev/null 2>&1 \
                    || die "Wine is not installed." "$afiExitError"
            fi
            wineBin="wine"
            wineServerBin="wineserver"
            wineBootBin="wineboot"
            winePfx="$afiInstallDir/wineprefixes/default"
            wineUser="${USER:-$(id -un)}"
            stateRecordSystem "runtime" "system Wine"
            ;;
        wine-fix)
            installResolveWineFixRuntime
            winePfx="$afiInstallDir/wineprefixes/default"
            wineUser="${USER:-$(id -un)}"
            stateRecordSystem "runtime" "patched Wine"
            ;;
        proton)
            installResolveProtonRuntime
            stateRecordSystem "runtime" "Proton $optProtonVersion (umu-launcher)"
            ;;
        *)
            die "Invalid runtime: $optRuntime" "$afiExitUsage"
            ;;
    esac

    export WINEPREFIX="$winePfx"
    export WINE="$wineBin"
    export WINESERVER="$wineServerBin"
    wineDownloadsDir="$winePfx/drive_c/users/$wineUser/Downloads"
    if [[ "${optRuntime:-wine}" == "proton" ]]; then
        export USER="$wineUser"
    fi
}

function installStepDependencies {
    depsRun
}

function installStepDownloads {
    downloadRun
    downloadGpuAssets "$gpuDriver"
}

function installCopyFile {
    local source="$1"
    local dest="$2"
    local mode="${3:-0644}"
    local action="created"

    [[ -f "$source" ]] \
        || die "Installer file is missing: $source" "$afiExitError"
    [[ -e "$dest" ]] && action="modified"

    ensureDir "$(dirname -- "$dest")"
    cp -f -- "$source" "$dest" \
        || die "Could not copy file: $dest" "$afiExitError"
    chmod "$mode" "$dest"
    stateRecordFile "$action" "$dest"
}

# winetricks' sandbox verb (isolate_home) replaces every symlink below
# drive_c/users/<user> that points into $HOME with a real directory. The link to
# the download cache must therefore be (re)created after the winetricks runs,
# not before them, or WebView2, the client installer and the registry imports
# look at an empty directory.
function installEnsureDownloadsLink {
    local link="$wineDownloadsDir"
    local target="$afiDownloadDir"
    local backup

    [[ -n "$link" && -n "$target" ]] \
        || die "The Downloads link target is not configured." "$afiExitError"
    ((optDryRun == 1)) && return 0

    ensureDir "$(dirname -- "$link")"
    ensureDir "$target"

    if [[ -L "$link" ]]; then
        [[ "$(readlink -- "$link")" == "$target" ]] && return 0
        rm -f -- "$link"
    elif [[ -e "$link" ]]; then
        if [[ ! -d "$link" ]]; then
            die "The prefix Downloads path is not a directory: $link" "$afiExitError"
        fi
        if [[ -n "$(ls -A -- "$link" 2>/dev/null)" ]]; then
            backup="$link.afi-backup-$(date +%Y%m%d-%H%M%S)"
            mv -- "$link" "$backup" \
                || die "Could not move the prefix Downloads directory aside." \
                    "$afiExitError"
            logWarn "Moved the prefix Downloads directory to $backup"
        else
            rmdir -- "$link" \
                || die "Could not replace the prefix Downloads directory: $link" \
                    "$afiExitError"
        fi
    fi

    ln -s -- "$target" "$link" \
        || die "Could not link $link to $target" "$afiExitError"
    stateRecordSystem "downloads" "linked $link"
}

function installStepPrefix {
    if ((optDryRun == 1)); then
        logInfo "[dry-run] would create or reuse the Wine prefix: $winePfx"
        return 0
    fi

    ensureDir "$afiInstallDir/bin"
    ensureDir "$afiInstallDir/logs"
    ensureDir "$afiInstallDir/resources/graphics"
    ensureDir "$afiInstallDir/resources/styles"
    ensureDir "$(dirname -- "$winePfx")"

    if [[ -d "$winePfx" && "${optPrefixMode:-reuse}" == "reuse" ]]; then
        logInfo "Reusing existing Wine prefix: $winePfx"
    else
        logInfo "Creating Wine prefix: $winePfx"
        rm -rf -- "$winePfx"
        ensureDir "$winePfx"
    fi

    export WINEPREFIX="$winePfx"
    export WINE="$wineBin"
    export WINESERVER="$wineServerBin"

    if [[ "${optRuntime:-wine}" == "proton" ]]; then
        export USER="$wineUser"
        umuResolvePaths
        [[ -x "$umuRunPath" ]] \
            || die "The umu-launcher wrapper is missing: $umuRunPath" "$afiExitError"
        logInfo "Initialising the Proton prefix with umu-launcher..."
        if ! "$umuRunPath" wineboot -u; then
            die "Could not initialise the Proton prefix with umu-launcher." \
                "$afiExitError" \
                "The Steam Runtime is downloaded on first use; check the network connection, then re-run with UMU_LOG=debug for launcher details."
        fi
        stateRecordSystem "prefix" "$winePfx"
        return 0
    fi

    if ! "$wineBootBin" --init; then
        die "Could not initialise the Wine prefix." "$afiExitError"
    fi

    "$wineServerBin" -w || true
    stateRecordSystem "prefix" "$winePfx"
}

function installRunLogged {
    local log="$1"
    shift

    if ! "$@" >>"$log" 2>&1; then
        die "Command failed: $*" "$afiExitError" "See $log"
    fi
}

# winetricks is copied next to the installation so it keeps running if the work
# directory is cleaned. Both the winetricks step and the dxvk step need it.
function installWinetrickStage {
    ((protonUmu == 1)) && return 0
    [[ -x "$winetricksBin" ]] && return 0
    winetricksBin="$afiInstallDir/bin/winetricks"
    installCopyFile "$afiDownloadDir/winetricks" "$winetricksBin" 0755
}

# The winetricks helpers expect the prefix environment to be exported.
function installWineToolEnv {
    export WINEPREFIX="$winePfx"
    export WINE="$wineBin"
    export WINESERVER="$wineServerBin"
}

function installWinetricksRun {
    local log="$1"
    shift
    local -a command

    if ((protonUmu == 1)); then
        command=(timeout -k 2m "$afiWineToolsTimeoutSec" \
            "$umuRunPath" winetricks "$@")
    else
        command=(timeout -k 2m "$afiWineToolsTimeoutSec" \
            "$winetricksBin" -q "$@")
    fi

    if ! "${command[@]}" >>"$log" 2>&1; then
        die "winetricks failed: $*" "$afiExitError" \
            "See $log. If a Windows dialog is open in the prefix, dismiss it and re-run; the step resumes."
    fi
}

function installWriteProtonOverrides {
    local path="$1"
    local content

    content='Windows Registry Editor Version 5.00

[HKEY_CURRENT_USER\Software\Wine\DllOverrides]
"adpclientservice.exe"="native"
"AdCefWebBrowser.exe"="builtin"
"msvcp140"="native"
"mfc140u"="native"
"winemenubuilder.exe"=""

[HKEY_CURRENT_USER\Software\Wine\X11 Driver]
"Managed"="Y"
"Decorated"="Y"
'
    printf '%s' "$content" >"$path" \
        || die "Could not write the Proton registry overrides: $path" \
            "$afiExitError"
}

# The bcp47langs override was a Wine < 11 workaround. An empty DllOverride
# disables the DLL, and Wine 11 implements bcp47langs: disabling it makes
# Fusion's locale lookup return null while the "Application Ready" task runs,
# which crashes NsTypes10.dll with 0xC0000005 (exit code 5). Existing
# installations may still carry the key, so it is removed on resume.
# shellcheck disable=SC2120  # doctor passes an explicit prefix
function installLegacyBcp47Present {
    local prefix="${1:-$winePfx}"
    local regFile="$prefix/user.reg"

    [[ -f "$regFile" ]] || return 1
    grep -qF 'bcp47langs' "$regFile" 2>/dev/null
}

function installRemoveLegacyBcp47Override {
    installLegacyBcp47Present || return 0

    if ((protonUmu == 1)); then
        "$umuRunPath" reg delete "HKCU\\Software\\Wine\\DllOverrides" \
            /v bcp47langs /f >/dev/null 2>&1 || true
    else
        "$wineBin" reg delete "HKCU\\Software\\Wine\\DllOverrides" \
            /v bcp47langs /f >/dev/null 2>&1 || true
    fi

    if installLegacyBcp47Present; then
        logWarn "Could not remove the legacy bcp47langs override; Fusion may crash on startup."
        summaryAddWarning "Legacy bcp47langs DLL override is still present."
        return 1
    fi

    stateJournal "registry" "removed" "legacy bcp47langs override"
    return 0
}

function installOverridesCheck {
    [[ "$(stateManifestGet system.overrides)" == "applied" ]] || return 1
    ! installLegacyBcp47Present || return 1
    # Installations from before the winemenubuilder override get one more run so
    # the stray "NLauncher Application" protocol entry disappears.
    [[ "$(stateManifestGet system.menu-integration)" == "winemenubuilder disabled" ]]
}

# Wine's winemenubuilder turns Windows URL-protocol and file-type registrations
# into desktop integration. Fusion adds a second launcher called "NLauncher
# Application" for x-scheme-handler/fusion360 next to ours, plus eight Autodesk
# file types, none of which can actually start Fusion (they run "wine start %u").
# The builder is disabled for this prefix and its output is dropped here; an
# empty DllOverride means "disabled" in Wine.
function installRemoveWineMenuIntegration {
    local extension path removed=0
    local appsDir="$HOME/.local/share/applications"

    ((optDryRun == 1)) && return 0

    for path in "$appsDir/wine-protocol-fusion360.desktop" \
        "$appsDir/wine/Programs/Autodesk" \
        "$HOME/.local/share/desktop-directories/wine-Programs-Autodesk.directory" \
        "$HOME/.config/menus/applications-merged/wine-Programs-Autodesk-Autodesk Fusion.menu"; do
        [[ -e "$path" ]] || continue
        if rm -rf -- "$path"; then
            logDebug "Removed Wine integration artefact: $path"
            removed=$((removed + 1))
        else
            logWarn "Could not remove $path"
        fi
    done

    for extension in cam360 f2d f2t f3d f3z fbrd flbr fsch; do
        path="$appsDir/wine-extension-$extension.desktop"
        [[ -f "$path" ]] || continue
        if rm -f -- "$path"; then
            logDebug "Removed Wine file-type handler: $path"
            removed=$((removed + 1))
        else
            logWarn "Could not remove $path"
        fi
    done

    rmdir "$appsDir/wine/Programs" "$appsDir/wine" 2>/dev/null || true

    if ((removed > 0)); then
        logInfo "Removed $removed Wine-generated desktop entries for Fusion."
        if ((optDryRun == 0)) && command -v update-desktop-database >/dev/null 2>&1; then
            update-desktop-database "$appsDir" 2>/dev/null || true
        fi
    fi

    stateRecordSystem "menu-integration" "winemenubuilder disabled"
    return 0
}

function installStepOverrides {
    local logDir="$afiInstallDir/logs"
    local regFile

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would apply the Fusion DLL overrides"
        return 0
    fi

    # The registry import goes through the prefix Downloads link, which a
    # resumed run may not have created yet (winetricks was skipped).
    installEnsureDownloadsLink

    export WINEPREFIX="$winePfx"
    export WINE="$wineBin"
    export WINESERVER="$wineServerBin"

    if ((protonUmu == 1)); then
        regFile="$wineDownloadsDir/autodesk_fusion_overrides.reg"
        installWriteProtonOverrides "$regFile"
        installRunLogged "$logDir/proton_registry.log" \
            "$umuRunPath" reg import \
            'C:\users\steamuser\Downloads\autodesk_fusion_overrides.reg'
    else
        "$wineBin" REG ADD "HKCU\\Software\\Wine\\DllOverrides" \
            /v "adpclientservice.exe" /t REG_SZ /d native /f
        "$wineBin" REG ADD "HKCU\\Software\\Wine\\DllOverrides" \
            /v "AdCefWebBrowser.exe" /t REG_SZ /d builtin /f
        "$wineBin" REG ADD "HKCU\\Software\\Wine\\DllOverrides" \
            /v "msvcp140" /t REG_SZ /d native /f
        "$wineBin" REG ADD "HKCU\\Software\\Wine\\DllOverrides" \
            /v "mfc140u" /t REG_SZ /d native /f
        "$wineBin" REG ADD "HKCU\\Software\\Wine\\DllOverrides" \
            /v "winemenubuilder.exe" /t REG_SZ /d "" /f
        "$wineBin" REG ADD "HKCU\\Software\\Wine\\X11 Driver" \
            /v "Managed" /t REG_SZ /d "Y" /f
        "$wineBin" REG ADD "HKCU\\Software\\Wine\\X11 Driver" \
            /v "Decorated" /t REG_SZ /d "Y" /f
    fi

    installRemoveLegacyBcp47Override \
        || summaryAddNote "Proton may crash until the bcp47langs override is removed."

    installRemoveWineMenuIntegration

    stateRecordSystem "overrides" "applied"
}

function installStepWinetricks {
    local logDir="$afiInstallDir/logs"
    local pinnedDir

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would configure the Wine prefix with winetricks"
        return 0
    fi

    downloadVerify

    installWinetrickStage

    wineDownloadsDir="$winePfx/drive_c/users/$wineUser/Downloads"

    installWineToolEnv

    logInfo "Applying the winetricks sandbox..."
    installWinetricksRun "$logDir/winetricks_sandbox.log" sandbox

    # .NET 2.0 is required by the .NET 4.x installers (wine bug 41727) and its
    # dialogs are the slowest part of the prefix setup, so it runs as its own
    # group with its own log and timeout.
    logInfo "Installing .NET components (this can take a while)..."
    installWinetricksRun "$logDir/winetricks_dotnet.log" dotnet20 dotnet48

    logInfo "Installing Windows components (this can take a while)..."
    installWinetricksRun "$logDir/winetricks_components.log" \
        atmlib gdiplus corefonts cjkfonts msxml4 msxml6 \
        vcrun2022 fontsmooth=rgb winhttp win10
    installWinetricksRun "$logDir/winetricks_cjkfonts_2.log" cjkfonts
    installWinetricksRun "$logDir/winetricks_win11.log" win11

    # The sandbox verb removed the link; the installers below need it.
    installEnsureDownloadsLink

    if ((protonUmu == 1)); then
        if ! timeout -k 5m 10m "$umuRunPath" \
            "$wineDownloadsDir/MicrosoftEdgeWebView2RuntimeInstallerX64.exe" \
            /silent /install >>"$logDir/WebView2_install.log" 2>&1; then
            logWarn "WebView2 installation did not complete successfully."
        fi
    elif ! timeout -k 5m 10m "$wineBin" \
        "$wineDownloadsDir/MicrosoftEdgeWebView2RuntimeInstallerX64.exe" \
        /silent /install >>"$logDir/WebView2_install.log" 2>&1; then
        logWarn "WebView2 installation did not complete successfully."
    fi

    if [[ "$gpuDriver" == "DXVK" ]]; then
        if ((protonUmu == 1)); then
            installRunLogged "$logDir/dxvk_registry.log" \
                "$umuRunPath" reg import \
                'C:\users\steamuser\Downloads\DXVK\DXVK.reg'
        else
            installRunLogged "$logDir/dxvk_registry.log" \
                "$wineBin" regedit.exe \
                "C:\\users\\$wineUser\\Downloads\\DXVK\\DXVK.reg"
        fi
    fi

    pinnedDir="$winePfx/drive_c/users/$wineUser/AppData/Roaming/Microsoft/Internet Explorer/Quick Launch/User Pinned"
    ensureDir "$pinnedDir"

    stateRecordSystem "winetricks" "components installed"
}

function installFixDeviceSettings {
    local productionDir="$winePfx/drive_c/Program Files/Autodesk/webdeploy/production"
    local dllPath
    local expectedPath

    [[ -d "$productionDir" ]] || return 0

    while IFS= read -r -d '' dllPath; do
        expectedPath="$(dirname -- "$(dirname -- "$dllPath")")/DeviceSettingsProvider.dll"
        if [[ ! -f "$expectedPath" ]]; then
            ln -sf "$dllPath" "$expectedPath"
            stateRecordSystem "dll" "linked $expectedPath"
        fi
    done < <(find "$productionDir" -path '*/ADPCER/DeviceSettingsProvider.dll' -print0 2>/dev/null)
}

function installPatchSiappdll {
    local qtFile
    local targetDir

    qtFile="$(find "$winePfx" -name 'Qt6WebEngineCore.dll' -printf '%T+ %p\n' 2>/dev/null \
        | sort -r | head -n1 | sed -r 's/^[^ ]+ //')"

    if [[ -z "$qtFile" ]]; then
        logWarn "Qt6WebEngineCore.dll not found; skipping the SpaceMouse patch."
        return 0
    fi

    targetDir="$(dirname -- "$qtFile")"
    if [[ -f "$targetDir/siappdll.dll" ]]; then
        cp -f "$targetDir/siappdll.dll" "$targetDir/siappdll.dll.bak"
    fi
    cp -f "$afiDownloadDir/siappdll.dll" "$targetDir/siappdll.dll" \
        || die "Could not patch siappdll.dll." "$afiExitError"
    stateRecordSystem "siappdll" "patched $targetDir/siappdll.dll"
}

function installCopyGpuOptions {
    local options="$afiDownloadDir/$gpuDriver/NMachineSpecificOptions.xml"
    local base
    local target

    if [[ ! -f "$options" ]]; then
        logWarn "GPU options file not found: $options"
        return 0
    fi

    for base in \
        "$winePfx/drive_c/users/$wineUser/AppData/Roaming" \
        "$winePfx/drive_c/users/$wineUser/AppData/Local" \
        "$winePfx/drive_c/users/$wineUser/Application Data"; do
        target="$base/Autodesk/Neutron Platform/Options"
        ensureDir "$target"
        cp -f "$options" "$target/NMachineSpecificOptions.xml" \
            || die "Could not copy GPU options into $target." "$afiExitError"
        stateRecordFile "modified" "$target/NMachineSpecificOptions.xml"
    done
}

# The webdeploy streamer writes FusionLauncher.exe.ini once it has finished
# installing/repairing the production tree. A placeholder .ini means the
# streamer never completed: Fusion then starts but cannot get past
# "Loading additional modules".
function installLauncherIniPath {
    find "$winePfx" -name 'FusionLauncher.exe.ini' -printf '%T+ %p\n' 2>/dev/null \
        | sort -r | head -n1 | sed -r 's/^[^ ]+ //' || true
}

function installLauncherConfigured {
    local ini
    local text
    local size

    ini="$(installLauncherIniPath)"
    [[ -n "$ini" && -f "$ini" ]] || return 1

    if command -v iconv >/dev/null 2>&1; then
        text="$(iconv -f UTF-16 -t UTF-8 "$ini" 2>/dev/null || true)"
        [[ -n "$text" ]] || return 1
        [[ "${text,,}" != *"place-holder"* ]] || return 1
        [[ "$text" == *"cmd = "* ]] || return 1
        return 0
    fi

    # Without iconv the placeholder (154 bytes) is still distinguishable from a
    # configured launcher config by size.
    size="$(stat -c '%s' "$ini" 2>/dev/null || printf '0')"
    ((size > 200))
}

function installClientCheck {
    installLauncherConfigured || return 1
    [[ -n "$(find "$winePfx" -name 'Fusion360.exe' -print -quit 2>/dev/null || true)" ]]
}


# Path of the vendor Identity Manager config, if one is installed in the prefix.
function installIdmConfigPath {
    find "$winePfx/drive_c/Program Files/Autodesk/AdskIdentityManager" \
        -name AdskIdentityManager.config -print -quit 2>/dev/null || true
}

# The vendor Identity Manager is what makes sign-in work: the bundled copy exits
# one second after its last client. See README.
function installIdmCheck {
    [[ -n "$(installIdmConfigPath)" ]]
}

function installStepIdm {
    local logDir="$afiInstallDir/logs"
    local archive="$afiDownloadDir/$afiIdentityManagerName"
    local source=""
    local extractDir="$afiWorkDir/fusion-idm"
    local installer=""
    local idmConfig=""
    local idmRunner=""
    local idmTempDir=""

    if ((protonUmu == 1)); then
        idmRunner="$umuRunPath"
    else
        idmRunner="$wineBin"
    fi

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would install the Autodesk Identity Manager into $winePfx"
        return 0
    fi

    if [[ -n "${optIdmInstaller:-}" ]]; then
        source="$optIdmInstaller"
        [[ -f "$source" ]] \
            || die "The --idm-installer file does not exist: $source" "$afiExitError"
    fi

    if [[ -z "${DISPLAY:-}" ]]; then
        die "Installing the Identity Manager needs a display (DISPLAY is not set)." \
            "$afiExitError" \
            "Run it from your desktop session, or pass --idm-installer."
    fi

    if [[ -z "$source" ]]; then
        downloadFetch "$afiIdentityManagerName" "$afiIdentityManagerUrl" \
            "$afiDownloadDir" "$afiIdentityManagerSha256"
        source="$archive"
    fi

    installer="$source"
    if [[ "$source" != *.exe ]]; then
        rm -rf -- "$extractDir" "$idmTempDir/afi-idm-setup.exe"
        ensureDir "$extractDir"
        tar -xJf "$source" -C "$extractDir" \
            || die "Could not extract the Identity Manager payload." "$afiExitError"
        installer="$extractDir/x64/AdskIdentityManager/AdskIdentityManager-Installer.exe"
        [[ -f "$installer" ]] \
            || die "The Identity Manager payload does not contain the installer." "$afiExitError"
    fi

    # The InstallBuilder payload crashes when Wine cannot map the current
    # directory ("could not open working directory"), so run it from inside the
    # prefix and hand it a Windows path.
    idmTempDir="$winePfx/drive_c/temp"
    ensureDir "$idmTempDir"
    cp -f -- "$installer" "$idmTempDir/afi-idm-setup.exe"         || die "Could not stage the Identity Manager installer." "$afiExitError"

    logInfo "Installing the Autodesk Identity Manager (unattended)..."
    if ! ( cd "$idmTempDir"         && timeout -k 2m 10m "$idmRunner" 'C:\temp\afi-idm-setup.exe' --mode unattended ) \
        >>"$logDir/idm-install.log" 2>&1; then
        die "The Identity Manager installer failed." "$afiExitError" \
            "See $logDir/idm-install.log"
    fi

    idmConfig="$(installIdmConfigPath)"
    [[ -n "$idmConfig" ]] \
        || die "The Identity Manager did not install itself." "$afiExitError" \
            "See $logDir/idm-install.log"

    # The extracted installer is only needed for this run; the archive stays in
    # the download cache for a repeat.
    rm -rf -- "$extractDir"

    stateRecordArtifact "$(dirname "$idmConfig")"
    summaryAddNote "Vendor Identity Manager installed (sign-in can complete)"
    logSuccess "Vendor Identity Manager installed"
}

# Fusion's QtWebEngine panels (Data Panel, Notification Area) render through
# ANGLE/D3D11. Proton ships DXVK; stock Wine falls back to its builtin D3D11,
# which ends up in the GL/EGL path and paints nothing. So DXVK is required on the
# Wine runtimes regardless of the driver chosen for the canvas.
function installDxvkMarkerPath {
    printf '%s' "$winePfx/.afi-dxvk-installed"
}

function installDxvkCheck {
    ((protonUmu == 1)) && return 0
    [[ -f "$(installDxvkMarkerPath)" ]]
}

function installStepDxvk {
    local logDir="$afiInstallDir/logs"

    if ((protonUmu == 1)); then
        return 0
    fi

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would install DXVK for the QtWebEngine panels"
        return 0
    fi

    downloadVerify
    installWinetrickStage
    installWineToolEnv

    logInfo "Installing DXVK (needed by the QtWebEngine panels on Wine)..."
    installWinetricksRun "$logDir/winetricks_dxvk.log" dxvk

    : >"$(installDxvkMarkerPath)"
    summaryAddNote "DXVK installed for the QtWebEngine panels"
    logSuccess "DXVK installed"
}

# Waits until the launcher is configured or the given installer process ends.
# The Autodesk Application Installer can finish its work and then keep a window
# open, waiting for a click nobody will give; the caller stops it as soon as the
# launcher is configured instead of waiting for it to exit.
function installWaitForLauncher {
    local passPid="$1"
    local attempts="${2:-240}"
    local interval="${afiLauncherWaitInterval:-5}"
    local i

    for ((i = 0; i < attempts; i++)); do
        installLauncherConfigured && return 0
        kill -0 "$passPid" 2>/dev/null || return 1
        sleep "$interval"
    done

    return 1
}

# The visible "Autodesk Application Installer" pass leaves its Windows-side
# processes running: stopping the wine wrapper is not enough, and a surviving
# streamer.exe keeps an "Autodesk Application Installer" window on screen that
# cannot be closed. Kill those processes, but only the ones that belong to this
# prefix, so a second installation or a running Fusion is never touched.
function installStopInstallerLeftovers {
    local proc name survivor
    local -a targets=()

    ((optDryRun == 1)) && return 0
    [[ -n "${winePfx:-}" && -d "$winePfx" ]] || return 0

    for name in "streamer.exe" "FusionClientInstaller.exe" "ADPClientService.exe"; do
        while IFS= read -r proc; do
            [[ -n "$proc" ]] || continue
            [[ "$proc" == "$$" || "$proc" == "$PPID" ]] && continue
            grep -qxF "WINEPREFIX=$winePfx" \
                <<<"$(tr '\0' '\n' <"/proc/$proc/environ" 2>/dev/null || true)" || continue
            targets+=("$proc")
        done < <(pgrep -f -- "$name" 2>/dev/null || true)
    done

    ((${#targets[@]} > 0)) || return 0

    logInfo "Stopping ${#targets[@]} leftover installer process(es)."
    kill "${targets[@]}" 2>/dev/null || true
    sleep 2
    for survivor in "${targets[@]}"; do
        kill -0 "$survivor" 2>/dev/null || continue
        kill -9 "$survivor" 2>/dev/null || true
        logDebug "Force-stopped leftover installer process $survivor"
    done
    return 0
}

function installStepClient {
    local logDir="$afiInstallDir/logs"
    local installer
    local fusionExe
    local wait
    local passPid

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would install the Fusion client into $winePfx"
        return 0
    fi

    downloadVerify
    installEnsureDownloadsLink

    installer="$wineDownloadsDir/FusionClientInstaller.exe"
    [[ -f "$installer" ]] \
        || die "Fusion client installer is missing: $installer" "$afiExitError" \
            "Download directory $afiDownloadDir contains: $(ls -A "$afiDownloadDir" 2>/dev/null | tr '\n' ' ')"

    logInfo "Installing the Autodesk Fusion client..."
    if ((protonUmu == 1)); then
        if ! timeout -k 10m 9m "$umuRunPath" "$installer" --quiet \
            >>"$logDir/FusionClientInstaller_1.log" 2>&1; then
            logWarn "The first Fusion client installation pass did not exit cleanly."
        fi

        if ! timeout -k 5m 1m "$umuRunPath" "$installer" --quiet \
            >>"$logDir/FusionClientInstaller_2.log" 2>&1; then
            logWarn "The second Fusion client installation pass did not exit cleanly."
        fi
    else
        if ! timeout -k 10m 9m "$wineBin" "$installer" --quiet \
            >>"$logDir/FusionClientInstaller_1.log" 2>&1; then
            logWarn "The first Fusion client installation pass did not exit cleanly."
        fi

        if ! timeout -k 5m 1m "$wineBin" "$installer" --quiet \
            >>"$logDir/FusionClientInstaller_2.log" 2>&1; then
            logWarn "The second Fusion client installation pass did not exit cleanly."
        fi
    fi

    if ! installLauncherConfigured; then
        logWarn "The silent installer passes did not configure the Fusion launcher."
        logInfo "Running the Autodesk Application Installer once without --quiet so the streamer can finish..."
        if ((protonUmu == 1)); then
            "$umuRunPath" "$installer" >>"$logDir/FusionClientInstaller_3.log" 2>&1 &
        else
            "$wineBin" "$installer" >>"$logDir/FusionClientInstaller_3.log" 2>&1 &
        fi
        passPid=$!

        # Stop the pass as soon as the launcher is configured: it may otherwise
        # sit in front of an open window for the whole timeout (observed after
        # the streamer ended in "VersionExists" and left the window up).
        if ! installWaitForLauncher "$passPid"; then
            logWarn "The visible Autodesk Application Installer pass did not configure the launcher in time."
        fi

        if kill -0 "$passPid" 2>/dev/null; then
            logInfo "Stopping the Autodesk Application Installer (its work is done)."
            kill "$passPid" 2>/dev/null || true
            sleep 2
            kill -9 "$passPid" 2>/dev/null || true
        fi
        wait "$passPid" 2>/dev/null || true
        pkill -f -- "$installer" 2>/dev/null || true

        # The streamer writes the launcher configuration shortly after it exits.
        for ((wait = 0; wait < 10; wait++)); do
            installLauncherConfigured && break
            sleep 6
        done
    fi

    installStopInstallerLeftovers

    if ! installLauncherConfigured; then
        die "The Autodesk installer did not configure the Fusion launcher." "$afiExitError" \
            "See $logDir/FusionClientInstaller_3.log and the webdeploy streamer log inside $winePfx."
    fi

    fusionExe="$(find "$winePfx" -name 'Fusion360.exe' -print -quit 2>/dev/null || true)"
    if [[ -z "$fusionExe" ]]; then
        logWarn "Fusion360.exe was not found after the client installation."
    else
        stateRecordArtifact "$fusionExe"
    fi

    installFixDeviceSettings
    installPatchSiappdll
    installCopyGpuOptions
    stateRecordSystem "client" "Autodesk Fusion client installed"
}

function installWriteFile {
    local dest="$1"
    local mode="$2"
    local content="$3"
    local action="created"

    [[ -e "$dest" ]] && action="modified"
    ensureDir "$(dirname -- "$dest")"
    printf '%s' "$content" >"$dest" \
        || die "Could not write file: $dest" "$afiExitError"
    chmod "$mode" "$dest"
    stateRecordFile "$action" "$dest"
}

# Writes the helper the launcher calls when Fusion exits non-zero. It bundles the
# Fusion-side logs so a crash can be diagnosed from one file instead of a hunt
# through the prefix.
function installWriteDiagnostics {
    local script="$afiInstallDir/bin/autodesk_fusion_diagnostics.sh"
    local content

    content='#!/usr/bin/env bash
#
# Bundles the Fusion-side diagnostics of the last launch.
#
set -uo pipefail

exitCode="${1:-0}"
exe="${2:-}"
startedAt="${3:-}"
logDir="'"$afiInstallDir"'/logs"
bundle="$logDir/last-launch.log"
appDir="${WINEPREFIX:-}/drive_c/users"

startEpoch=0
if [[ -n "$startedAt" ]]; then
    startEpoch="$(date -d "$startedAt" +%s 2>/dev/null || echo 0)"
fi

# Logs from earlier runs must not be attributed to this launch.
function newerThanStart {
    local file="$1"

    (( startEpoch == 0 )) && return 0
    [[ "$(stat -c %Y "$file" 2>/dev/null || echo 0)" -ge "$startEpoch" ]]
}

{
    printf "started=%s\n" "${startedAt:-unknown}"
    printf "finished=%s\n" "$(date -Iseconds)"
    printf "exit=%s\n" "$exitCode"
    printf "exe=%s\n" "$exe"
    printf "prefix=%s\n" "${WINEPREFIX:-unknown}"

    # Newest Fusion application log of this launch
    appLog="$(ls -t "$appDir"/*/AppData/Local/Autodesk/Neutron\ Platform/logs/AppLogFile*.log 2>/dev/null | head -n1)"
    if [[ -n "$appLog" && -f "$appLog" ]] && newerThanStart "$appLog"; then
        printf "\n== %s (last 40 lines) ==\n" "$appLog"
        tail -n 40 "$appLog"
    else
        printf "\n== no Fusion AppLog written after this launch started ==\n"
        printf "This usually means another Fusion instance was already running, or Fusion failed before logging.\n"
        if [[ -n "$appLog" ]]; then
            printf "Newest AppLog instead: %s (%s)\n" "$appLog" "$(stat -c %y "$appLog" 2>/dev/null)"
        fi
    fi

    # Crash marker Fusion writes for a crashed run
    crashMarker="$(ls -t "$appDir"/*/AppData/Local/Autodesk/Neutron\ Platform/logs/AppLogFile*.md 2>/dev/null | head -n1)"
    if [[ -n "$crashMarker" && -f "$crashMarker" ]] && newerThanStart "$crashMarker"; then
        printf "\n== %s ==\n" "$crashMarker"
        cat "$crashMarker"
    fi

    # Proton log, only when PROTON_LOG=1 was used
    steamLog="$(ls -t "$HOME"/steam-*.log 2>/dev/null | head -n1)"
    if [[ -n "$steamLog" && -f "$steamLog" ]] && newerThanStart "$steamLog"; then
        printf "\n== %s (errors) ==\n" "$steamLog"
        grep -aE "err:|Unhandled exception|page fault|Backtrace" "$steamLog" 2>/dev/null | tail -n 40
    else
        printf "\n== no Proton log written after this launch started ==\n"
        printf "Use PROTON_LOG=1 to capture one for the next attempt.\n"
    fi

    # Identity service activity of this launch
    idLog="$(ls -t "$appDir"/*/AppData/Local/Autodesk/Identity\ Services/Log/IdServices.log 2>/dev/null | head -n1)"
    if [[ -n "$idLog" && -f "$idLog" ]] && newerThanStart "$idLog"; then
        printf "\n== %s (last 20 lines) ==\n" "$idLog"
        tail -n 20 "$idLog"
        if grep -aq "No SSO server is running" "$idLog" 2>/dev/null; then
            printf "\nThe Identity Manager discarded the sign-in code: no SSO server is running.\n"
        fi
    else
        printf "\n== no Identity Services activity after this launch started ==\n"
        printf "Fusion may be waiting for the vendor Identity Manager (see README).\n"
    fi

    # The bundled Identity Manager quits one second after its last client
    # disconnected, so the browser callback usually finds no server. The
    # vendor-installed Identity Manager (registered under
    # HKLM\SOFTWARE\Autodesk\AdskIdentityManager) keeps a five-minute idle delay
    # and is what Fusion uses on Windows.
    idmConfig="$(find "${WINEPREFIX:-/nonexistent}/drive_c/Program Files/Autodesk/AdskIdentityManager" \
        -name AdskIdentityManager.config -print -quit 2>/dev/null || true)"
    if [[ -n "${WINEPREFIX:-}" && -z "$idmConfig" ]]; then
        printf "\n== vendor Identity Manager not installed ==\n"
        printf "Fusion falls back to its bundled Identity Manager, which exits one second after\n"
        printf "its last client, so the browser callback arrives with no server left. Install the\n"
        printf "Autodesk Identity Manager package into the prefix; Fusion picks it up through\n"
        printf "HKLM\\\\SOFTWARE\\\\Autodesk\\\\AdskIdentityManager. See README, section\n"
        printf "\"Sign-in needs the vendor Identity Manager\".\n"
    fi

    # Autodesk helpers that can outlive Fusion and confuse the next launch
    helpers="$(pgrep -af "[A]DPClientService|[A]dskIdentityManager|[F]usionLauncher|[s]treamer.exe" 2>/dev/null | head -n 10 || true)"
    if [[ -n "$helpers" ]]; then
        printf "\n== Autodesk helper processes still running ==\n%s\n" "$helpers"
    fi
} >"$bundle" 2>/dev/null

printf "Fusion exited with code %s\n" "$exitCode" >&2
case "$exitCode" in
    5) printf "Note: 5 is STATUS_ACCESS_VIOLATION (0xC0000005) - Fusion crashed.\n" >&2 ;;
    6) printf "Note: another Fusion instance was already running.\n" >&2 ;;
esac
printf "Diagnostics: %s\n" "$bundle" >&2
exit 0
'

    installWriteFile "$script" 0755 "$content"
}

function installDimmerHidden {
    # Effective request: an explicit flag wins, otherwise the stored choice.
    if ((optNoDimmer == 1)); then
        printf '1'
        return 0
    fi

    if ((optDimmer == 1)); then
        printf '0'
        return 0
    fi

    case "$(stateManifestGet system.dimmer)" in
        hidden*|requested*) printf '1' ;;
        *) printf '0' ;;
    esac
}

function installWriteLauncher {
    local launcher="$afiInstallDir/bin/autodesk_fusion_launcher.sh"
    local idmLauncher="$afiInstallDir/bin/autodesk_fusion_idm.sh"
    local diagnosticsScript="$afiInstallDir/bin/autodesk_fusion_diagnostics.sh"
    local action="created"
    local idmAction="created"
    local protonLauncherCommand=""
    local dimmerHidden=0

    if ((protonUmu == 1)); then
        protonLauncherCommand="$protonCommandPath"
    elif [[ -n "$protonDirectory" ]]; then
        protonLauncherCommand="$protonDirectory/proton"
    fi

    [[ -e "$launcher" ]] && action="modified"
    [[ -e "$idmLauncher" ]] && idmAction="modified"

    # The launcher is regenerated whenever its version changes, so the choice has
    # to survive a later `install` that does not repeat the flag: --no-dimmer is
    # stored in the manifest and --dimmer clears it again.
    dimmerHidden="$(installDimmerHidden)"
    if ((dimmerHidden == 1)); then
        if patchWineHasDimmerSupport "$wineBin"; then
            summaryAddNote "Modal dimmer overlay hidden (AFI_NO_DIMMER)"
            ((optNoDimmer == 1)) && stateRecordSystem "dimmer" "hidden"
        else
            logWarn "This runtime carries no dimmer patch; the dimmer overlay stays."
            summaryAddWarning "--no-dimmer was requested but the runtime cannot hide the dimmer."
            ((optNoDimmer == 1)) && stateRecordSystem "dimmer" "requested, not supported by the runtime"
        fi
    elif ((optDimmer == 1)); then
        stateRecordSystem "dimmer" "kept"
    fi

    ensureDir "$afiInstallDir/bin"
    installWriteDiagnostics
    {
        printf '#!/usr/bin/env bash\n'
        printf 'set -euo pipefail\n\n'
        printf 'WINEPREFIX=%q\n' "$winePfx"
        printf 'export WINEPREFIX\n'
        printf 'WINE=%q\n' "$wineBin"
        printf 'PROTON=%q\n' "$protonLauncherCommand"
        printf 'STEAM_COMPAT_CLIENT_INSTALL_PATH=%q\n' "$steamClientPath"
        printf 'STEAM_COMPAT_DATA_PATH=%q\n' "$protonPrefixDirectory"
        printf 'USER=%q\n' "$wineUser"
        printf 'export USER\n\n'
        printf '# afi-launcher-version=%s\n' "$afiLauncherVersion"
        if ((dimmerHidden == 1)); then
            printf '# afi-no-dimmer\n'
            printf 'AFI_NO_DIMMER=1\n'
            printf 'export AFI_NO_DIMMER\n'
        fi
        printf 'WINESERVER=%q\n' "$wineServerBin"
        printf 'LAUNCHER=""\n'
        printf 'launcherIni="$(find "$WINEPREFIX" -name FusionLauncher.exe.ini -printf "%%T+ %%p\\n" 2>/dev/null | sort -r | head -n1 | sed -r "s/^[^ ]+ //")"\n'
        printf 'if [[ -n "$launcherIni" ]] && command -v iconv >/dev/null 2>&1; then\n'
        printf '    if ! grep -qi "place-holder" <<<"$(iconv -f UTF-16 -t UTF-8 "$launcherIni" 2>/dev/null || true)"; then\n'
        printf '        launcherExe="$(dirname "$launcherIni")/FusionLauncher.exe"\n'
        printf '        if [[ -f "$launcherExe" ]]; then\n'
        printf '            LAUNCHER="$launcherExe"\n'
        printf '        fi\n'
        printf '    fi\n'
        printf 'fi\n'
        printf 'if [[ -z "$LAUNCHER" ]]; then\n'
        printf '    LAUNCHER="$(find "$WINEPREFIX" -name Fusion360.exe -printf "%%T+ %%p\\n" 2>/dev/null | sort -r | head -n1 | sed -r "s/^[^ ]+ //")"\n'
        printf 'fi\n'
        printf 'status=0\n'
        printf 'if [[ -z "$LAUNCHER" ]]; then\n'
        printf '    echo "Neither FusionLauncher.exe nor Fusion360.exe was found in $WINEPREFIX" >&2\n'
        printf '    exit 1\n'
        printf 'fi\n\n'
        printf 'if command -v flock >/dev/null 2>&1; then\n'
        printf '    exec 8>%q\n' "$afiInstallDir/logs/launcher.lock"
        printf '    if ! flock -n 8; then\n'
        printf '        echo "Fusion is already starting or running from $WINEPREFIX." >&2\n'
        printf '        echo "Close that instance (or wait for it) and start again." >&2\n'
        printf '        if command -v notify-send >/dev/null 2>&1; then\n'
        printf '            notify-send "Autodesk Fusion" "Fusion is already running in $WINEPREFIX." || true\n'
        printf '        elif command -v zenity >/dev/null 2>&1; then\n'
        printf '            zenity --warning --text="Fusion is already running." --timeout=10 || true\n'
        printf '        fi\n'

        printf '        exit 6\n'
        printf '    fi\n'
        printf 'fi\n\n'
        printf '    # A killed wineserver can leave winedevice.exe behind and wedge the\n'
        printf '    # prefix; the lock above guarantees no other instance of this\n'
        printf '    # installation is running, so anything left belongs to a dead session.\n'
        printf '    if [[ -n "$WINESERVER" ]]; then\n'
        printf '        stalePid="$("$WINESERVER" -p 2>/dev/null || true)"\n'
        printf '        if [[ -n "$stalePid" ]]; then\n'
        printf '            echo "Ending a previous Wine session (pid $stalePid) before starting." >&2\n'
        printf '            "$WINESERVER" -k >/dev/null 2>&1 || true\n'
        printf '            sleep 2\n'
        printf '        fi\n'
        printf '    fi\n'
        printf '    for staleProc in $(pgrep -f "[w]inedevice.exe" 2>/dev/null || true); do\n'
        printf '        if grep -qxF "WINEPREFIX=$WINEPREFIX" <<<"$(tr "\\0" "\\n" <"/proc/$staleProc/environ" 2>/dev/null || true)"; then\n'
        printf '            kill "$staleProc" 2>/dev/null || true\n'
        printf '        fi\n'
        printf '    done\n\n'
        printf 'startedAt="$(date -Iseconds)"\n'
        printf 'if [[ -n "$PROTON" ]]; then\n'
        printf "    PATH=%q:\$PATH\n" "$afiInstallDir/bin"
        printf '    export PATH\n'
        printf '    UMU_CONTAINER_NSENTER=1\n'
        printf '    export UMU_CONTAINER_NSENTER\n'
        printf '    if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" && -S "/run/user/$(id -u)/bus" ]]; then\n'
        printf '        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"\n'
        printf '        export DBUS_SESSION_BUS_ADDRESS\n'
        printf '    fi\n'
        printf '    # End the session once Fusion has closed: lingering helpers (ADP,\n'
        printf '    # WebView2, Identity Manager) and the container runtime would keep the\n'
        printf '    # wrapper - and the single-instance lock - alive otherwise.\n'
        printf '    sessionClosedFlag=%q\n' "$afiInstallDir/logs/session-closed"
        printf '    rm -f "$sessionClosedFlag"\n'
        printf '    (\n'
        printf '        for _ in $(seq 1 180); do\n'
        printf '            pgrep -f "^C:.*Fusion" >/dev/null 2>&1 && break\n'
        printf '            sleep 1\n'
        printf '        done\n'
        printf '        while pgrep -f "^C:.*Fusion" >/dev/null 2>&1; do sleep 2; done\n'
        printf '        sleep 8\n'
        printf '        : >"$sessionClosedFlag"\n'
        printf '        pkill -f wineserver >/dev/null 2>&1 || true\n'
        printf '        if [[ -n "$WINESERVER" ]]; then "$WINESERVER" -k >/dev/null 2>&1 || true; fi\n'
        printf '        pkill -f "umu/umu-run" >/dev/null 2>&1 || true\n'
        printf '        pkill -f "srt-bwrap|pv-adverb|pressure-vessel" >/dev/null 2>&1 || true\n'
        printf '    ) &\n'
        printf '    sessionWatchdog=$!\n'


        printf '    STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM_COMPAT_CLIENT_INSTALL_PATH" \\\n'
        printf '    STEAM_COMPAT_DATA_PATH="$STEAM_COMPAT_DATA_PATH" \\\n'
        printf '    "$PROTON" run "$LAUNCHER" || status=$?\n'
        printf '    kill "$sessionWatchdog" 2>/dev/null || true\n'
        printf '    if [[ -f "$sessionClosedFlag" ]]; then\n'
        printf '        status=0\n'
        printf '        rm -f "$sessionClosedFlag"\n'
        printf '    fi\n'

        printf 'else\n'
        printf '    "$WINE" "$LAUNCHER" || status=$?\n'
        printf 'fi\n\n'
        printf 'if ((status != 0)); then\n'
        printf '    %q "$status" "$LAUNCHER" "$startedAt" || true\n' "$diagnosticsScript"
        printf 'fi\n'
        printf 'exit "$status"\n'
    } >"$launcher"
    chmod 0755 "$launcher"
    stateRecordFile "$action" "$launcher"

    {
        printf '#!/usr/bin/env bash\n'
        printf 'set -euo pipefail\n\n'
        printf 'WINEPREFIX=%q\n' "$winePfx"
        printf 'export WINEPREFIX\n'
        printf 'WINE=%q\n' "$wineBin"
        printf 'PROTON=%q\n' "$protonLauncherCommand"
        printf 'PROTON_BIN=%q\n' "${protonDirectory:+$protonDirectory/proton}"

        printf 'STEAM_COMPAT_CLIENT_INSTALL_PATH=%q\n' "$steamClientPath"
        printf 'STEAM_COMPAT_DATA_PATH=%q\n' "$protonPrefixDirectory"
        printf 'USER=%q\n' "$wineUser"
        printf 'export USER\n\n'
        printf 'IDM="$(find "$WINEPREFIX" -name AdskIdentityManager.exe -print -quit)"\n'
        printf 'if [[ -z "$IDM" ]]; then\n'
        printf '    echo "AdskIdentityManager.exe was not found in $WINEPREFIX" >&2\n'
        printf '    exit 1\n'
        printf 'fi\n\n'
        printf 'if [[ -n "$PROTON" ]]; then\n'
        printf "    PATH=%q:\$PATH\n" "$afiInstallDir/bin"
        printf '    export PATH\n'
        printf '    launchClient=""\n'
        printf '    busName=""\n'
        printf '    archDir="pressure-vessel"\n'
        printf '    case "$(uname -m)" in\n'
        printf '        aarch64|arm64) archDir="pressure-vessel-arm64" ;;\n'
        printf '    esac\n'
        printf '    launchClient="$(find "$HOME/.local/share/umu" -maxdepth 4 -path "*/$archDir/bin/steam-runtime-launch-client" -type f -print -quit 2>/dev/null || true)"\n'
        printf '    if [[ -n "$launchClient" ]]; then\n'
        printf '        if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" && -S "/run/user/$(id -u)/bus" ]]; then\n'
        printf '            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"\n'
        printf '            export DBUS_SESSION_BUS_ADDRESS\n'
        printf '        fi\n'
        printf '        busName="$(timeout 10 "$launchClient" --list 2>/dev/null | sed -n "s/^--bus-name=\\(com\\.steampowered\\.App[0-9a-f]*\\)$/\\1/p" | head -n1 || true)"\n'
        printf '    fi\n'
        printf '    # A second container cannot start while Fusion runs, so deliver the\n'
        printf '    # callback into the running one instead.\n'
        printf '    if [[ -n "$busName" ]]; then\n'
        printf '        # Inside the container the real Proton must be used: our wrapper\n'
        printf '        # would start another container instead of re-entering this one.\n'
        printf '        innerProton="${PROTON_BIN:-$PROTON}"\n'
        printf '        timeout 300 "$launchClient" --bus-name="$busName" -- "$innerProton" runinprefix "$IDM" "$@"\n'
        printf '        exit $?\n'
        printf '    fi\n'

        printf '    STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM_COMPAT_CLIENT_INSTALL_PATH" \\\n'
        printf '    STEAM_COMPAT_DATA_PATH="$STEAM_COMPAT_DATA_PATH" \\\n'
        printf '    "$PROTON" run "$IDM" "$@"\n'
        printf 'else\n'
        printf '    "$WINE" "$IDM" "$@"\n'
        printf 'fi\n'
    } >"$idmLauncher"
    chmod 0755 "$idmLauncher"
    stateRecordFile "$idmAction" "$idmLauncher"
}

function installDesktopCheck {
    local launcher="$afiInstallDir/bin/autodesk_fusion_launcher.sh"
    local diagnostics="$afiInstallDir/bin/autodesk_fusion_diagnostics.sh"
    local wantDimmer

    [[ -x "$launcher" && -x "$diagnostics" ]] || return 1
    # Regenerate the launcher whenever its generated content changes.
    grep -qF "# afi-launcher-version=$afiLauncherVersion" "$launcher" 2>/dev/null || return 1

    # ... and when the dimmer choice no longer matches the launcher.
    wantDimmer="$(installDimmerHidden)"
    if ((wantDimmer == 1)); then
        grep -qF 'AFI_NO_DIMMER=1' "$launcher" 2>/dev/null
    else
        ! grep -qF 'AFI_NO_DIMMER=1' "$launcher" 2>/dev/null
    fi
}

function installStepDesktop {
    local applicationsDir="$HOME/.local/share/applications"
    local desktopFile="$applicationsDir/autodesk-fusion-${afiInstallId}.desktop"
    local idmDesktop="$applicationsDir/adskidmgr-opener-${afiInstallId}.desktop"
    local currentHandler

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would create desktop entries and the launcher"
        return 0
    fi

    ensureDir "$applicationsDir"
    installCopyFile "$afiDownloadDir/autodesk_fusion.svg" \
        "$afiInstallDir/resources/graphics/autodesk_fusion.svg" 0644
    installWriteLauncher

    installWriteFile "$desktopFile" 0644 "[Desktop Entry]
Version=1.0
Type=Application
Name=Autodesk Fusion (${optRuntime:-wine}, $afiInstallId)
Comment=Autodesk Fusion on Linux
Exec=\"$afiInstallDir/bin/autodesk_fusion_launcher.sh\"
Path=$afiInstallDir/bin
Icon=$afiInstallDir/resources/graphics/autodesk_fusion.svg
Terminal=false
Categories=Graphics;3DGraphics;
StartupNotify=true
"

    installWriteFile "$idmDesktop" 0644 "[Desktop Entry]
Version=1.0
Type=Application
Name=Autodesk Fusion Identity Manager (${optRuntime:-wine}, $afiInstallId)
Comment=Handles Autodesk identity callbacks
Exec=\"$afiInstallDir/bin/autodesk_fusion_idm.sh\" %u
MimeType=x-scheme-handler/adskidmgr;
NoDisplay=true
Terminal=false
"

    update-desktop-database "$applicationsDir" 2>/dev/null || true

    currentHandler="$(xdg-mime query default x-scheme-handler/adskidmgr 2>/dev/null || true)"
    if ((optSetDefault == 1)) || [[ -z "$currentHandler" ]]; then
        systemMimeDefault "x-scheme-handler/adskidmgr" \
            "adskidmgr-opener-${afiInstallId}.desktop"
    else
        logInfo "Keeping existing adskidmgr MIME handler: $currentHandler"
    fi

    stateRecordSystem "desktop" "created $desktopFile"
}

function installRunExtension {
    local file="$1"
    local logFile="$afiInstallDir/logs/extensions.log"

    if [[ ! -f "$afiDownloadDir/extensions/$file" ]]; then
        logWarn "Extension package is missing: $file"
        return 0
    fi

    if [[ "$file" == *.msi ]]; then
        if ((protonUmu == 1)); then
            if ! "$umuRunPath" msiexec /i \
                "C:\\users\\steamuser\\Downloads\\extensions\\$file" /quiet \
                >>"$logFile" 2>&1; then
                logWarn "Extension installation failed: $file"
                return 0
            fi
        elif ! "$wineBin" msiexec /i \
            "C:\\users\\$wineUser\\Downloads\\extensions\\$file" /quiet \
            >>"$logFile" 2>&1; then
            logWarn "Extension installation failed: $file"
            return 0
        fi
    elif ((protonUmu == 1)); then
        if ! "$umuRunPath" "$wineDownloadsDir/extensions/$file" \
            >>"$logFile" 2>&1; then
            logWarn "Extension installation failed: $file"
            return 0
        fi
    elif ! "$wineBin" "$wineDownloadsDir/extensions/$file" \
        >>"$logFile" 2>&1; then
        logWarn "Extension installation failed: $file"
        return 0
    fi

    stateRecordSystem "extension" "$file"
}

function installStepExtensions {
    local extensions="${optExtensions:-}"
    local names=()
    local name
    local entry
    local file

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would install extensions: ${extensions:-none}"
        return 0
    fi

    [[ -n "$extensions" ]] || return 0
    [[ "$extensions" == "all" ]] && extensions="$afiAllExtensionNames"

    installEnsureDownloadsLink

    IFS=',' read -r -a names <<<"$extensions"

    for name in "${names[@]}"; do
        name="${name# }"
        name="${name% }"
        [[ -n "$name" ]] || continue

        entry="${afiExtensionFiles[$name]-}"
        if [[ -z "$entry" ]]; then
            logWarn "Unknown extension requested: $name"
            continue
        fi

        file="${entry%%|*}"
        installRunExtension "$file"
    done
}

function installFinalize {
    stateRecordSystem "install" "completed"
    summaryAddNote "Launcher: $afiInstallDir/bin/autodesk_fusion_launcher.sh"
    logSuccess "Autodesk Fusion installation completed: $afiInstallDir"
}

function installRun {
    stateStartInstall
    installCheckDisk
    installResolveGpu

    stepRegister "dependencies" "" "installStepDependencies" ""
    stepRegister "downloads" "downloadCheck" "installStepDownloads" ""
    stepRegister "python" "pythonProtonCheck" "pythonProtonPrepare" ""
    stepRegister "umu" "umuProtonCheck" "umuProtonPrepare" ""
    stepRegister "prefix" "" "installStepPrefix" ""
    stepRegister "winetricks" "" "installStepWinetricks" ""
    stepRegister "dxvk" "installDxvkCheck" "installStepDxvk" ""
    stepRegister "overrides" "installOverridesCheck" "installStepOverrides" ""
    stepRegister "idm" "installIdmCheck" "installStepIdm" ""
    stepRegister "client" "installClientCheck" "installStepClient" ""
    stepRegister "extensions" "" "installStepExtensions" ""
    stepRegister "desktop" "installDesktopCheck" "installStepDesktop" ""

    stepRun "dependencies"
    stepRun "downloads"

    installResolveRuntime
    stateManifestSet "prefix" "$winePfx"
    stateManifestSet "runtime" "${optRuntime:-wine}"

    stepRun "python"
    stepRun "umu"
    stepRun "prefix"
    stepRun "winetricks"
    stepRun "dxvk"
    stepRun "overrides"
    stepRun "idm"
    stepRun "client"
    stepRun "extensions"
    stepRun "desktop"

    # A resumed run can inherit leftovers from an attempt that was interrupted
    # before the client step could clean up after itself.
    installStopInstallerLeftovers

    installFinalize
}

# shellcheck shell=bash
# shellcheck disable=SC2154
#
# umu-launcher integration for standalone Proton.
#
# GE-Proton is built in the SteamRT 4 SDK and therefore requires the Steam
# Runtime (glibc 2.38+ on current builds). Running the Proton binary directly on
# older hosts such as Ubuntu 22.04 fails at ntdll.so. umu-launcher is the
# supported way to run Proton outside Steam: it pulls the matching Steam Runtime
# and runs Proton inside it. The bundle is installed into the installation
# directory and the Steam Runtime is downloaded on first use.
#
# umu picks the container from the Proton build's toolmanifest.vdf. A build
# without require_tool_appid is treated as a host tool and runs on the host
# loader, so that field is validated before the wrappers are written.
#

readonly afiUmuArchiveName="umu-launcher-${afiDefaultUmuVersion}-zipapp.tar"
readonly afiUmuUrl="https://github.com/Open-Wine-Components/umu-launcher/releases/download/${afiDefaultUmuVersion}/${afiUmuArchiveName}"

umuRunPath=""
umuZipPath=""
umuDataPath=""
umuGameId="umu-0"
protonCommandPath=""
umuRuntimeAppid=""
umuRuntimeVariant=""

function umuResolvePaths {
    umuRunPath="$afiInstallDir/bin/autodesk_fusion_umu.sh"
    protonCommandPath="$afiInstallDir/bin/autodesk_fusion_proton.sh"
    umuZipPath="$afiInstallDir/umu/umu-run"
    umuDataPath="${XDG_DATA_HOME:-$HOME/.local/share}/umu"
}

function umuVersionFile {
    printf '%s' "$afiInstallDir/umu/.afi-umu-version"
}

# Maps the Steam Runtime appid declared by a Proton build's toolmanifest.vdf to
# the umu runtime variant that ships it.
function umuRuntimeVariantForAppid {
    case "$1" in
        1391110) printf '%s' "steamrt2" ;;
        1628350) printf '%s' "steamrt3" ;;
        4183110) printf '%s' "steamrt4" ;;
        4185400) printf '%s' "steamrt4-arm64" ;;
        *) return 1 ;;
    esac
}

# Reads require_tool_appid from a Proton build's toolmanifest.vdf. Without that
# appid umu treats the build as a host tool and runs it directly on the host,
# which fails whenever the host glibc is older than the build requires
# (GLIBC_2.38 on Ubuntu 22.04).
function umuRequiredToolAppid {
    local directory="$1"
    local manifest="$directory/toolmanifest.vdf"
    local appid

    [[ -f "$manifest" ]] || return 1
    appid="$(sed -n 's/^[[:space:]]*"require_tool_appid"[[:space:]]*"\([0-9][0-9]*\)".*/\1/p' \
        "$manifest" | head -n1)"
    [[ -n "$appid" ]] || return 1
    printf '%s' "$appid"
}

# Resolves the container runtime umu will use for the current Proton runtime.
function umuResolveContainerRuntime {
    local appid
    local variant

    appid="$(umuRequiredToolAppid "$protonDirectory" || true)"
    [[ -n "$appid" ]] || return 1

    variant="$(umuRuntimeVariantForAppid "$appid" || true)"
    [[ -n "$variant" ]] || return 1

    umuRuntimeAppid="$appid"
    umuRuntimeVariant="$variant"
}

# The Steam Runtime container is created with unprivileged user namespaces.
function umuUserNamespacesAvailable {
    local maxNamespaces

    maxNamespaces="$(cat /proc/sys/user/max_user_namespaces 2>/dev/null || true)"
    if [[ -n "$maxNamespaces" && "$maxNamespaces" == "0" ]]; then
        return 1
    fi

    return 0
}

function umuContainerRuntimeFile {
    local runtimePath="$1"
    local variant="$2"

    printf '%s' "$runtimePath/$variant/mtree.txt.gz"
}

function umuArchivePath {
    printf '%s' "$afiDownloadDir/$afiUmuArchiveName"
}

function umuWriteFile {
    local path="$1"
    local content="$2"
    local action="created"

    [[ -e "$path" ]] && action="modified"
    ensureDir "$(dirname -- "$path")"
    printf '%s' "$content" >"$path" \
        || die "Could not write the umu-launcher file: $path" "$afiExitError"
    chmod 0755 "$path"
    stateRecordFile "$action" "$path"
}

function umuEnsureArchive {
    local archive
    local marker

    archive="$(umuArchivePath)"
    marker="$(umuVersionFile)"

    downloadFetch "$afiUmuArchiveName" "$afiUmuUrl"
    ((optDryRun == 1)) && return 0

    if [[ -x "$umuZipPath" && -f "$marker" \
        && "$(cat -- "$marker" 2>/dev/null)" == "$afiDefaultUmuVersion" \
        && "$optRefresh" -eq 0 ]]; then
        return 0
    fi

    rm -rf -- "$afiInstallDir/umu"
    ensureDir "$afiInstallDir"
    tar -xf "$archive" -C "$afiInstallDir" \
        || die "Could not extract umu-launcher $afiDefaultUmuVersion." \
            "$afiExitError"

    [[ -f "$umuZipPath" ]] \
        || die "umu-launcher archive did not contain umu/umu-run." "$afiExitError"

    chmod 0755 "$umuZipPath"
    printf '%s\n' "$afiDefaultUmuVersion" >"$marker"
    stateRecordFile "created" "$umuZipPath"
    stateRecordArtifact "$afiInstallDir/umu"
}

function umuWriteWrapper {
    local content

    content="#!/usr/bin/env bash
set -euo pipefail

WINEPREFIX=$(printf '%q' "$protonPrefixDirectory")
export WINEPREFIX
PROTONPATH=$(printf '%q' "$protonDirectory")
export PROTONPATH
GAMEID=$(printf '%q' "$umuGameId")
export GAMEID
USER=steamuser
export USER
unset STEAM_COMPAT_DATA_PATH STEAM_COMPAT_CLIENT_INSTALL_PATH STEAM_COMPAT_INSTALL_PATH
unset WINE WINESERVER

exec $(printf '%q' "$afiInstallDir/bin/python3") $(printf '%q' "$umuZipPath") \"\$@\"
"

    umuWriteFile "$umuRunPath" "$content"
}

# Accepts the Proton CLI shape ("run <exe> ...") used by the installer and the
# generated launchers, and forwards to the umu wrapper.
function umuWriteProtonCommand {
    local content

    content="#!/usr/bin/env bash
set -euo pipefail

if [[ \"\${1:-}\" == \"run\" ]]; then
    shift
fi

exec $(printf '%q' "$umuRunPath") \"\$@\"
"

    umuWriteFile "$protonCommandPath" "$content"
}

function umuConfirmRuntime {
    local variant="${umuRuntimeVariant:-the matching}"

    ((optYes == 1)) && return 0

    if ! askYesNo \
        "Download the $variant Steam Runtime for Proton? It needs about 2–3 GB on first use." \
        "yes"; then
        die "The umu Steam Runtime download was declined." "$afiExitError"
    fi
}

function umuProtonCheck {
    local marker
    local manifest="$afiInstallManifestDir/manifest"

    [[ "${optRuntime:-wine}" == "proton" ]] || return 0
    umuResolvePaths
    pythonResolveProtonInterpreter || return 1

    marker="$(umuVersionFile)"
    [[ -x "$afiInstallDir/bin/python3" && -x "$umuRunPath" ]] || return 1
    [[ -x "$protonCommandPath" ]] || return 1
    [[ -f "$umuZipPath" && -f "$marker" ]] || return 1
    [[ "$(cat -- "$marker" 2>/dev/null)" == "$afiDefaultUmuVersion" ]] || return 1
    umuResolveContainerRuntime || return 1
    [[ "$(stateManifestGet umuRuntimeVariant "$manifest" 2>/dev/null)" == "$umuRuntimeVariant" ]] \
        || return 1
    grep -qF -- "$protonDirectory" "$umuRunPath" 2>/dev/null || return 1
    grep -qF -- "$umuZipPath" "$umuRunPath" 2>/dev/null || return 1
    grep -qF -- "$umuRunPath" "$protonCommandPath" 2>/dev/null || return 1
}

function umuProtonPrepare {
    local runtimeFile
    local downloadNeeded=0

    [[ "${optRuntime:-wine}" == "proton" ]] || return 0
    umuResolvePaths

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would install umu-launcher $afiDefaultUmuVersion"
        logInfo "[dry-run] would run Proton inside the Steam Runtime container"
        logInfo "[dry-run] would write the Proton runner: $umuRunPath"
        downloadFetch "$afiUmuArchiveName" "$afiUmuUrl"
        return 0
    fi

    pythonResolveProtonInterpreter \
        || die "No Python $afiProtonPythonMinVersion+ interpreter is available for umu-launcher." \
            "$afiExitError"
    [[ -x "$afiInstallDir/bin/python3" ]] \
        || die "The Proton Python shim is missing: $afiInstallDir/bin/python3" \
            "$afiExitError"
    [[ -f "$protonDirectory/toolmanifest.vdf" ]] \
        || die "The Proton runtime has no toolmanifest.vdf: $protonDirectory" \
            "$afiExitError"
    [[ -f "$protonDirectory/protonfixes/winetricks" ]] \
        || die "The Proton runtime has no protonfixes/winetricks: $protonDirectory" \
            "$afiExitError"

    # Proton has to run inside the Steam Runtime container, otherwise the host
    # loader is used and the build fails when the host glibc is too old.
    if ! umuResolveContainerRuntime; then
        die "Proton cannot be containerised with umu-launcher." "$afiExitError" \
            "Missing or unknown require_tool_appid in $protonDirectory/toolmanifest.vdf." \
            "Without it umu runs Proton on the host, which fails when the host glibc is older than the Proton build requires."
    fi

    if ! umuUserNamespacesAvailable; then
        logWarn "Unprivileged user namespaces are disabled; the Steam Runtime container may not start."
        summaryAddWarning "Unprivileged user namespaces are disabled; Proton may not run."
    fi

    logInfo "Proton will run inside the Steam Runtime: $umuRuntimeVariant (appid $umuRuntimeAppid)"

    if [[ ! -e "$umuDataPath" ]]; then
        umuConfirmRuntime
    fi

    runtimeFile="$(umuContainerRuntimeFile "$umuDataPath" "$umuRuntimeVariant")"
    [[ -f "$runtimeFile" ]] || downloadNeeded=1

    umuEnsureArchive
    umuWriteWrapper
    umuWriteProtonCommand

    stateManifestSet "umuVersion" "$afiDefaultUmuVersion"
    stateManifestSet "umuRunPath" "$umuRunPath"
    stateManifestSet "umuRuntimePath" "$umuDataPath"
    stateManifestSet "umuRuntimeAppid" "$umuRuntimeAppid"
    stateManifestSet "umuRuntimeVariant" "$umuRuntimeVariant"
    stateRecordSystem "umu" "launcher $afiDefaultUmuVersion with $umuRuntimeVariant"

    # The Steam Runtime is downloaded on first use. Record it for removal only
    # when this installer is the one that creates the umu data directory.
    if [[ ! -e "$umuDataPath" ]]; then
        stateRecordArtifact "$umuDataPath"
        stateAddUndo "removeUmuRuntime|$umuDataPath"
    fi

    if ((downloadNeeded == 1)); then
        summaryAddNote \
            "The $umuRuntimeVariant Steam Runtime is downloaded on first launch (2–3 GB)."
    fi

    summaryAddNote \
        "Proton runner: umu-launcher $afiDefaultUmuVersion ($umuRuntimeVariant container)"
    logSuccess "Proton runner: umu-launcher $afiDefaultUmuVersion ($umuRuntimeVariant)"
}


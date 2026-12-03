# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Patch handling for Wine and Proton sources.
#

readonly afiCaptionlessPatchName="wine-captionless-popups.patch"
readonly afiCaptionlessPatchUrl="$afiRepoUrl/files/setup/data/wine-captionless-popups.patch"
afiCaptionlessPatchPath=""

# Patches bundled with the installer and applied to the Wine source. The headers in
# resources/wine-patches/ carry the rationale of each one:
# - wine-offscreen-swap-sync: complete an offscreen EGL swap before Wine copies it
#   to the parent window (cryinkfly/Autodesk-Fusion-360-on-Linux#723).
# - winex11-owned-toolwindow-not-fullscreen: the dimming overlay of a modal dialog
#   is no longer treated as fullscreen and raised above the dialog (#20 in the
#   Lolig4 fork).
# - win32u-vulkan-wait-for-present: same one-frame problem for the Vulkan/DXVK
#   present path, which is what Fusion's canvas uses with --gpu nvidia/amd.
# - winex11-raise-managed-windows: Fusion raises its modal dialog above the
#   dimming overlay with SWP_NOACTIVATE, a pure z-order change that never reached
#   X, so the overlay stayed on top and the dialog was invisible (black box).
readonly afiBundledPatchNames=(
    "wine-offscreen-swap-sync.patch"
    "winex11-owned-toolwindow-not-fullscreen.patch"
    "win32u-vulkan-wait-for-present.patch"
    "winex11-raise-managed-windows.patch"
)

function patchApply {
    local sourceDir="$1"
    local patchFile="$2"

    [[ -d "$sourceDir" ]] \
        || die "Patch source directory does not exist: $sourceDir" "$afiExitError"
    [[ -f "$patchFile" ]] \
        || die "Patch file does not exist: $patchFile" "$afiExitError"

    if ((optDryRun == 1)); then
        logInfo "[dry-run] apply $(basename -- "$patchFile") in $sourceDir"
        return 0
    fi

    if ( cd "$sourceDir" && patch -p1 --dry-run <"$patchFile" >/dev/null 2>&1 ); then
        if ! ( cd "$sourceDir" && patch -p1 <"$patchFile" ); then
            die "Patch failed to apply: $patchFile" "$afiExitError"
        fi
        stateRecordSystem "patch" "applied $(basename -- "$patchFile") in $sourceDir"
        logInfo "Applied $(basename -- "$patchFile")"
        return 0
    fi

    if ( cd "$sourceDir" && patch -R -p1 --dry-run <"$patchFile" >/dev/null 2>&1 ); then
        logInfo "Patch already applied: $(basename -- "$patchFile")"
        return 0
    fi

    die "Patch does not match the source tree: $patchFile" "$afiExitError"
}

function patchEnsureCaptionlessPatch {
    downloadFetch "$afiCaptionlessPatchName" "$afiCaptionlessPatchUrl"
    afiCaptionlessPatchPath="$afiDownloadDir/$afiCaptionlessPatchName"
}

# Applies every bundled patch in order. Re-running is safe: patchApply reports
# patches that are already present instead of failing.
function patchApplyBundled {
    local sourceDir="$1"
    local name
    local file

    for name in "${afiBundledPatchNames[@]}"; do
        file="$afiInstallerDir/resources/wine-patches/$name"
        [[ -f "$file" ]] \
            || die "The bundled Wine patch is missing: $file" "$afiExitError"
        patchApply "$sourceDir" "$file"
    done
}

function patchRun {
    local sourceDir="${1-}"
    local patchFile

    [[ -n "$sourceDir" ]] \
        || die "patchRun requires a source directory." "$afiExitError"

    patchEnsureCaptionlessPatch
    patchFile="$afiCaptionlessPatchPath"
    patchApply "$sourceDir" "$patchFile"

    patchApplyBundled "$sourceDir"
}

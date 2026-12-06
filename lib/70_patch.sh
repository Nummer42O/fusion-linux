# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Patch handling for Wine and Proton sources.
#

readonly afiCaptionlessPatchName="wine-captionless-popups.patch"
readonly afiCaptionlessPatchUrl="$afiRepoUrl/files/setup/data/wine-captionless-popups.patch"
afiCaptionlessPatchPath=""

# Patches bundled with the installer and applied to the Wine source. The first two
# fix the one-frame-late copy of offscreen surfaces (GL and Vulkan), the rest are the
# stacking series from the Lolig4 fork: owned tool windows become managed windows so
# the window manager can keep palettes and modal dialogs in order. The headers in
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
# - winex11-hide-dimmer-overlay: behind a modal dialog Fusion lays a translucent
#   black overlay. With AFI_NO_DIMMER set (install --no-dimmer) that overlay gets
#   an empty bounding shape, because the opacity Fusion writes is applied before
#   the compositor manages the window and is therefore ignored. Applied last: it
#   patches the same file as the three winex11 patches above.
readonly afiBundledPatchNames=(
    "win32u-vulkan-wait-for-present.patch"
    "wine-offscreen-swap-sync.patch"
    "winex11-owned-tool-windows.patch"
    "winex11-owned-toolwindow-not-fullscreen.patch"
    "winex11-raise-managed-windows.patch"
    "server-expose-keep-owned-above-owner.patch"
    "winex11-hide-dimmer-overlay.patch"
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
# wine-captionless-popups.patch made captionless popups and popups that own popups
# unmanaged, which kept Fusion's dimming overlay and dialogs override-redirect where
# no window manager could order them. winex11-owned-tool-windows.patch replaces it,
# so a tree that still carries the old patch gets it reversed first.
function patchRemoveObsoleteCaptionless {
    local sourceDir="$1"
    local file

    ((optDryRun == 1)) && return 0

    patchEnsureCaptionlessPatch >/dev/null 2>&1 || return 0
    file="$afiCaptionlessPatchPath"
    [[ -f "$file" ]] || return 0

    if ( cd "$sourceDir" && patch -R -p1 --dry-run <"$file" >/dev/null 2>&1 ); then
        logInfo "Reversing the obsolete $(basename -- "$file") (replaced by winex11-owned-tool-windows)"
        ( cd "$sourceDir" && patch -R -p1 <"$file" ) \
            || die "Could not reverse the obsolete captionless patch." "$afiExitError"
        stateRecordSystem "patch" "reversed $(basename -- "$file") in $sourceDir"
    fi
}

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

# Reports whether the Wine runtime next to <wineBin> carries the optional dimmer
# patch. doctor uses this to tell "the build supports --no-dimmer" from "the
# launcher asks for something this runtime cannot do".
function patchWineHasDimmerSupport {
    local wineBin="${1-}"
    local driverShared
    local matches

    [[ -n "$wineBin" ]] || return 1
    driverShared="$(dirname -- "$wineBin")/../lib/wine/x86_64-unix/winex11.so"
    [[ -f "$driverShared" ]] || return 1
    command -v strings >/dev/null 2>&1 || return 1

    # `grep -q` exits at the first match, which sends SIGPIPE to `strings`. With
    # `set -o pipefail` (the entrypoint enables it) that made a patched runtime
    # look unpatched, so the count is read in full instead.
    matches="$(strings -a "$driverShared" 2>/dev/null \
        | grep -c -e 'afi_is_dimmer' -e 'AFI_NO_DIMMER' || true)"
    (( matches > 0 ))
}

function patchRun {
    local sourceDir="${1-}"
    local patchFile

    [[ -n "$sourceDir" ]] \
        || die "patchRun requires a source directory." "$afiExitError"

    patchRemoveObsoleteCaptionless "$sourceDir"
    patchApplyBundled "$sourceDir"
}

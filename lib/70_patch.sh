# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Patch handling for Wine and Proton sources.
#

readonly afiCaptionlessPatchName="wine-captionless-popups.patch"
readonly afiCaptionlessPatchUrl="$afiRepoUrl/files/setup/data/wine-captionless-popups.patch"
afiCaptionlessPatchPath=""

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

function patchRun {
    local sourceDir="${1-}"
    local patchFile

    [[ -n "$sourceDir" ]] \
        || die "patchRun requires a source directory." "$afiExitError"

    patchEnsureCaptionlessPatch
    patchFile="$afiCaptionlessPatchPath"
    patchApply "$sourceDir" "$patchFile"
}

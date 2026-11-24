# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Status and clean commands. Status is available from Phase 0; clean follows in Phase 6.
#

function statusRun {
    local installed="no"
    local manifest="no"
    local registry="no"
    local warning
    local warningsJson=""
    local separator=""

    [[ -d "$afiInstallDir" ]] && installed="yes"
    [[ -f "$afiRegistryFile" ]] && registry="yes"
    [[ -f "$afiInstallManifestDir/manifest" ]] && manifest="yes"

    if ((${#afiSummaryWarnings[@]} > 0)); then
        for warning in "${afiSummaryWarnings[@]}"; do
            warningsJson+="${separator}\"$(jsonEscape "$warning")\""
            separator=","
        done
    fi

    if ((optJson == 1)); then
        printf '{'
        printf '"version":"%s",' "$(jsonEscape "$afiVersion")"
        printf '"command":"status",'
        printf '"platform":"%s",' "$(jsonEscape "$platformName")"
        printf '"support":"%s",' "$(jsonEscape "$platformSupportLabel")"
        printf '"aptAvailable":%s,' "$([[ $platformAptAvailable -eq 1 ]] && echo true || echo false)"
        printf '"workDir":"%s",' "$(jsonEscape "$afiWorkDir")"
        printf '"installDir":"%s",' "$(jsonEscape "$afiInstallDir")"
        printf '"installDirPresent":%s,' "$([[ $installed == yes ]] && echo true || echo false)"
        printf '"runtimeDir":"%s",' "$(jsonEscape "$afiRuntimeDir")"
        printf '"stateDir":"%s",' "$(jsonEscape "$afiStateHome")"
        printf '"registry":"%s",' "$(jsonEscape "$afiRegistryFile")"
        printf '"registryPresent":%s,' "$([[ $registry == yes ]] && echo true || echo false)"
        printf '"manifest":"%s",' "$(jsonEscape "$afiInstallManifestDir/manifest")"
        printf '"manifestPresent":%s,' "$([[ $manifest == yes ]] && echo true || echo false)"
        printf '"warnings":[%s]' "$warningsJson"
        printf '}\n'
        return 0
    fi

    printf '%s %s\n' "$afiName" "$afiVersion"
    printf 'Platform: %s (%s)\n' "$platformName" "$platformSupportLabel"
    printf 'APT available: %s\n' "$([[ $platformAptAvailable -eq 1 ]] && printf 'yes' || printf 'no')"
    printf 'Work directory: %s\n' "$afiWorkDir"
    printf 'Install directory: %s (%s)\n' \
        "$afiInstallDir" "$([[ $installed == yes ]] && printf 'present' || printf 'not present')"
    printf 'Runtime directory: %s\n' "$afiRuntimeDir"
    printf 'State directory: %s\n' "$afiStateHome"
    printf 'Registry: %s (%s)\n' \
        "$afiRegistryFile" "$([[ $registry == yes ]] && printf 'present' || printf 'not initialized')"
    printf 'Manifest: %s (%s)\n' \
        "$afiInstallManifestDir/manifest" "$([[ $manifest == yes ]] && printf 'present' || printf 'not present')"

    if ((${#afiSummaryWarnings[@]} > 0)); then
        printf 'Warnings:\n'
        for warning in "${afiSummaryWarnings[@]}"; do
            printf '  - %s\n' "$warning"
        done
    fi
}

function cleanRun {
    notImplemented "Cleaning work artifacts" "Phase 6"
}

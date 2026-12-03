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
    local registryJson=""
    local registrySeparator=""
    local registryCount=0
    local registryLines=()
    local manifestPath="$afiInstallManifestDir/manifest"
    local manifestState=""
    local recordedWine=""
    local manifestId=""
    local manifestPrefix=""
    local manifestSteps=0
    local manifestUndo=0
    local manifestPython=""
    local manifestPythonInterpreter=""
    local manifestPythonManaged=""
    local manifestUmuVersion=""
    local manifestUmuRuntime=""
    local manifestUmuVariant=""
    local id
    local state
    local runtime
    local installDir
    local updatedAt

    [[ -d "$afiInstallDir" ]] && installed="yes"
    [[ -f "$afiRegistryFile" ]] && registry="yes"
    [[ -f "$manifestPath" ]] && manifest="yes"

    if [[ -f "$manifestPath" ]]; then
        manifestState="$(stateManifestGet state "$manifestPath")"
        manifestId="$(stateManifestGet id "$manifestPath")"
        manifestPrefix="$(stateManifestGet prefix "$manifestPath")"
        manifestSteps="$(grep -c '^step\.' "$manifestPath" 2>/dev/null || true)"
        manifestUndo="$(grep -c '^undo\.' "$manifestPath" 2>/dev/null || true)"
        manifestPython="$(stateManifestGet pythonVersion "$manifestPath")"
        manifestPythonInterpreter="$(stateManifestGet pythonInterpreter "$manifestPath")"
        manifestPythonManaged="$(stateManifestGet pythonManaged "$manifestPath")"
        manifestUmuVersion="$(stateManifestGet umuVersion "$manifestPath")"
        manifestUmuRuntime="$(stateManifestGet umuRuntimePath "$manifestPath")"
        manifestUmuVariant="$(stateManifestGet umuRuntimeVariant "$manifestPath")"
    fi

    if [[ -s "$afiRegistryFile" ]]; then
        while IFS=$'\t' read -r id state runtime installDir updatedAt; do
            [[ -n "$id" ]] || continue
            registryCount=$((registryCount + 1))
            registryLines+=("$id | $state | ${runtime:-none} | $installDir | ${updatedAt:-unknown}")
            if [[ ! -d "$installDir" ]]; then
                summaryAddWarning "Registered installation directory is missing: $installDir"
            fi
            registryJson+="${registrySeparator}{\"id\":\"$(jsonEscape "$id")\",\"state\":\"$(jsonEscape "$state")\",\"runtime\":\"$(jsonEscape "$runtime")\",\"installDir\":\"$(jsonEscape "$installDir")\",\"updatedAt\":\"$(jsonEscape "$updatedAt")\"}"
            registrySeparator=","
        done <"$afiRegistryFile"
    fi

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
        printf '"registryCount":%d,' "$registryCount"
        printf '"manifest":"%s",' "$(jsonEscape "$manifestPath")"
        printf '"manifestPresent":%s,' "$([[ $manifest == yes ]] && echo true || echo false)"
        printf '"manifestState":"%s",' "$(jsonEscape "$manifestState")"
        printf '"manifestId":"%s",' "$(jsonEscape "$manifestId")"
        printf '"manifestPrefix":"%s",' "$(jsonEscape "$manifestPrefix")"
        printf '"pythonVersion":"%s",' "$(jsonEscape "$manifestPython")"
        printf '"pythonInterpreter":"%s",' "$(jsonEscape "$manifestPythonInterpreter")"
        printf '"pythonManaged":"%s",' "$(jsonEscape "$manifestPythonManaged")"
        printf '"umuVersion":"%s",' "$(jsonEscape "$manifestUmuVersion")"
        printf '"umuRuntimePath":"%s",' "$(jsonEscape "$manifestUmuRuntime")"
        printf '"umuRuntimeVariant":"%s",' "$(jsonEscape "$manifestUmuVariant")"
        printf '"manifestSteps":%s,' "${manifestSteps:-0}"
        printf '"manifestUndoActions":%s,' "${manifestUndo:-0}"
        printf '"installations":[%s],' "$registryJson"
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
        "$manifestPath" "$([[ $manifest == yes ]] && printf 'present' || printf 'not present')"
    if [[ "$manifest" == "yes" ]]; then
        printf 'Manifest state: %s\n' "${manifestState:-unknown}"
        printf 'Install ID: %s\n' "${manifestId:-unknown}"
        printf 'Prefix: %s\n' "${manifestPrefix:-not recorded}"
        if [[ -n "$manifestPython" ]]; then
            printf 'Proton Python: %s (%s, %s)\n' \
                "$manifestPython" "${manifestPythonManaged:-unknown}" \
                "${manifestPythonInterpreter:-not recorded}"
        fi
        if [[ -n "$manifestUmuVersion" ]]; then
            printf 'Proton runner: umu-launcher %s (%s)\n' \
                "$manifestUmuVersion" "${manifestUmuRuntime:-not recorded}"
            if [[ -n "$manifestUmuVariant" && -n "$manifestUmuRuntime" ]]; then
                printf 'Steam Runtime: %s (%s)\n' \
                    "$manifestUmuVariant" \
                    "$([[ -f "$manifestUmuRuntime/$manifestUmuVariant/mtree.txt.gz" ]] \
                        && printf 'installed' || printf 'downloaded on first launch')"
            fi
        fi
        printf 'Recorded steps: %s\n' "${manifestSteps:-0}"
        printf 'Recorded undo actions: %s\n' "${manifestUndo:-0}"
    fi

    if ((registryCount > 0)); then
        printf 'Registered installations: %d\n' "$registryCount"
        for id in "${registryLines[@]}"; do
            printf '  - %s\n' "$id"
        done
    else
        printf 'Registered installations: none\n'
    fi

    if ((${#afiSummaryWarnings[@]} > 0)); then
        printf 'Warnings:\n'
        for warning in "${afiSummaryWarnings[@]}"; do
            printf '  - %s\n' "$warning"
        done
    fi
}

function doctorCheck {
    local label="$1"
    shift

    if "$@" >/dev/null 2>&1; then
        logSuccess "$label"
        return 0
    fi

    logWarn "$label"
    return 1
}

function doctorRun {
    local manifestPath="$afiInstallManifestDir/manifest"
    local manifestState=""
    local manifestRuntime=""
    local manifestPrefix=""
    local manifestProton=""
    local manifestPython=""
    local manifestUmuVersion=""
    local manifestUmuRuntime=""
    local manifestUmuVariant=""
    local protonAppid=""
    local protonVariant=""
    local protonRuntimeDir=""
    local fusionProduction=""
    local fusionExe=""
    local fusionOptions=""
    local fusionDriver=""
    local fusionWebView=""
    local fusionIdmConfig=""
    local issues=0
    local id
    local state
    local runtime
    local dir
    local updatedAt

    statusRun

    logInfo "Doctor checks:"

    doctorCheck "apt-get available" command -v apt-get || issues=$((issues + 1))
    doctorCheck "curl available" command -v curl || issues=$((issues + 1))
    doctorCheck "git available" command -v git || issues=$((issues + 1))
    doctorCheck "flock available" command -v flock || issues=$((issues + 1))
    doctorCheck "xdg-mime available" command -v xdg-mime || issues=$((issues + 1))
    doctorCheck "work directory writable" test -w "$afiWorkDir" || issues=$((issues + 1))

    if [[ -f "$manifestPath" ]]; then
        manifestState="$(stateManifestGet state "$manifestPath")"
        manifestRuntime="$(stateManifestGet runtime "$manifestPath")"
        manifestPrefix="$(stateManifestGet prefix "$manifestPath")"
        manifestProton="$(stateManifestGet protonVersion "$manifestPath")"
        manifestPython="$(stateManifestGet pythonInterpreter "$manifestPath")"
        manifestUmuVersion="$(stateManifestGet umuVersion "$manifestPath")"
        manifestUmuRuntime="$(stateManifestGet umuRuntimePath "$manifestPath")"
        manifestUmuVariant="$(stateManifestGet umuRuntimeVariant "$manifestPath")"

        if [[ "$manifestState" == "installed" ]]; then
            logSuccess "Manifest state is installed."
        else
            logWarn "Manifest state is ${manifestState:-unknown}."
            issues=$((issues + 1))
        fi

        if [[ -n "$manifestPrefix" && -d "$manifestPrefix" ]]; then
            logSuccess "Wine prefix exists: $manifestPrefix"
        else
            logWarn "Wine prefix is missing or not recorded: ${manifestPrefix:-none}"
            issues=$((issues + 1))
        fi

        case "$manifestRuntime" in
            wine)
                doctorCheck "System Wine available" command -v wine || issues=$((issues + 1))
                ;;
            wine-fix)
                # The runtime may have been built in a work directory that the
                # current invocation does not know about, so trust the artefact
                # recorded in the manifest first.
                recordedWine="$(sed -n "s|^artifact\.\(.*/bin/wine\)=.*|\1|p" \
                    "$manifestPath" 2>/dev/null | head -n1)"
                if [[ -n "$recordedWine" ]]; then
                    doctorCheck "Patched Wine available" test -x "$recordedWine" \
                        || issues=$((issues + 1))
                else
                    doctorCheck "Patched Wine available in $afiWineBuildDir" \
                        test -x "$afiWineBuildDir/bin/wine" \
                        || issues=$((issues + 1))
                fi
                ;;
            proton)
                doctorCheck "Proton runtime available" \
                    test -x "$afiRuntimeDir/${manifestProton:-$afiDefaultProtonVersion}/proton" \
                    || issues=$((issues + 1))
                if [[ -n "$manifestPython" ]] \
                    && pythonInterpreterSupported "$manifestPython"; then
                    logSuccess "Proton Python available: $manifestPython"
                else
                    logWarn "Proton Python is missing or older than $afiProtonPythonMinVersion."
                    issues=$((issues + 1))
                fi
                doctorCheck "Proton Python shim available" \
                    test -x "$afiInstallDir/bin/python3" \
                    || issues=$((issues + 1))
                if [[ -n "$manifestUmuVersion" ]]; then
                    doctorCheck "umu-launcher bundle available" \
                        test -f "$afiInstallDir/umu/umu-run" \
                        || issues=$((issues + 1))
                    doctorCheck "umu-launcher wrapper available" \
                        test -x "$afiInstallDir/bin/autodesk_fusion_umu.sh" \
                        || issues=$((issues + 1))
                    doctorCheck "Proton command wrapper available" \
                        test -x "$afiInstallDir/bin/autodesk_fusion_proton.sh" \
                        || issues=$((issues + 1))
                    protonRuntimeDir="$afiRuntimeDir/${manifestProton:-$afiDefaultProtonVersion}"
                    protonAppid="$(umuRequiredToolAppid "$protonRuntimeDir" || true)"
                    protonVariant="$(umuRuntimeVariantForAppid "$protonAppid" || true)"
                    if [[ -z "$protonAppid" ]]; then
                        logWarn "Proton manifest declares no require_tool_appid; Proton would run on the host (glibc mismatch risk)."
                        issues=$((issues + 1))
                    elif [[ -z "$protonVariant" ]]; then
                        logWarn "Unknown Steam Runtime appid in the Proton manifest: $protonAppid"
                        issues=$((issues + 1))
                    else
                        logSuccess "Proton container runtime: $protonVariant (appid $protonAppid)"
                        if [[ -n "$manifestUmuVariant" && "$manifestUmuVariant" != "$protonVariant" ]]; then
                            logWarn "Recorded Steam Runtime '$manifestUmuVariant' differs from the Proton manifest '$protonVariant'."
                            issues=$((issues + 1))
                        fi
                        if [[ -n "$manifestUmuRuntime" ]]; then
                            if [[ -f "$manifestUmuRuntime/$protonVariant/mtree.txt.gz" ]]; then
                                logSuccess "Steam Runtime installed: $manifestUmuRuntime/$protonVariant"
                            else
                                logInfo "Steam Runtime not downloaded yet: $manifestUmuRuntime/$protonVariant"
                            fi
                        fi
                        if ! umuUserNamespacesAvailable; then
                            logWarn "Unprivileged user namespaces are disabled; the Steam Runtime container may not start."
                            issues=$((issues + 1))
                        fi
                    fi
                else
                    logWarn "No umu-launcher information recorded; reinstall to refresh."
                    issues=$((issues + 1))
                fi
                ;;
        esac

        if [[ -n "$manifestPrefix" && -d "$manifestPrefix" ]]; then
            fusionProduction="$manifestPrefix/drive_c/Program Files/Autodesk/webdeploy/production"
            if [[ -d "$fusionProduction" ]]; then
                fusionExe="$(find "$fusionProduction" -maxdepth 2 -name 'Fusion360.exe' \
                    -printf '%T+ %p\n' 2>/dev/null | sort -r | head -n1 \
                    | sed -r 's/^[^ ]+ //' || true)"
                if [[ -n "$fusionExe" ]]; then
                    logSuccess "Fusion client present: $fusionExe"
                else
                    logWarn "Fusion360.exe is missing below $fusionProduction"
                    issues=$((issues + 1))
                fi
            else
                logWarn "Fusion production directory is missing: $fusionProduction"
                issues=$((issues + 1))
            fi

            fusionOptions="$(find "$manifestPrefix/drive_c/users" -maxdepth 8 \
                -path '*Autodesk/Neutron Platform/Options/NMachineSpecificOptions.xml' \
                2>/dev/null | head -n1 || true)"
            if [[ -n "$fusionOptions" ]] && command -v iconv >/dev/null 2>&1; then
                fusionDriver="$(iconv -f UTF-16 -t UTF-8 "$fusionOptions" 2>/dev/null \
                    | sed -n 's/.*driverOptionId[^V]*Value="\([^"]*\)".*/\1/p' \
                    | head -n1)"
                if [[ -n "$fusionDriver" ]]; then
                    logInfo "Fusion graphics driver: $fusionDriver"
                fi
            fi

            fusionWebView="$(find "$manifestPrefix/drive_c" -name 'msedgewebview2.exe' \
                -print -quit 2>/dev/null || true)"
            if [[ -n "$fusionWebView" ]]; then
                logSuccess "WebView2 runtime present"
            else
                logWarn "WebView2 runtime is not installed in the prefix"
                issues=$((issues + 1))
            fi

            if installLegacyBcp47Present "$manifestPrefix"; then
                logWarn "Legacy bcp47langs DLL override present; Fusion crashes with exit code 5 (NsTypes10)."
                issues=$((issues + 1))
            else
                logSuccess "No legacy bcp47langs override"
            fi

            dimmerLauncher="$afiInstallDir/bin/autodesk_fusion_launcher.sh"
            dimmerEnabled=0
            if grep -q '^AFI_NO_DIMMER=1' "$dimmerLauncher" 2>/dev/null; then
                dimmerEnabled=1
            fi
            if ((dimmerEnabled == 1)); then
                if patchWineHasDimmerSupport "${recordedWine:-$afiWineBuildDir/bin/wine}"; then
                    logSuccess "Modal dimmer overlay hidden (AFI_NO_DIMMER)"
                else
                    logWarn "AFI_NO_DIMMER is set but this runtime has no dimmer patch; the overlay stays."
                    issues=$((issues + 1))
                fi
            else
                logInfo "Modal dimmer overlay kept (install --no-dimmer hides it)"
            fi

            fusionIdmConfig="$(find "$manifestPrefix/drive_c/Program Files/Autodesk/AdskIdentityManager" \
                -name 'AdskIdentityManager.config' -print -quit 2>/dev/null || true)"
            if [[ -n "$fusionIdmConfig" ]]; then
                logSuccess "Vendor Identity Manager installed (sign-in can complete)"
            else
                logWarn "Vendor Identity Manager missing; Fusion uses its bundled copy, which quits after 1s (see README)."
                issues=$((issues + 1))
            fi
        fi
    else
        logWarn "No manifest in the selected installation directory."
        issues=$((issues + 1))
    fi

    if [[ -s "$afiRegistryFile" ]]; then
        while IFS=$'\t' read -r id state runtime dir updatedAt; do
            [[ -n "$id" ]] || continue
            if [[ ! -d "$dir" ]]; then
                logWarn "Registry entry points to a missing directory: $id -> $dir"
                issues=$((issues + 1))
            fi
        done <"$afiRegistryFile"
    fi

    if ((issues > 0)); then
        logWarn "Doctor found $issues issue(s)."
        return 1
    fi

    logSuccess "No issues found."
    return 0
}

function cleanPath {
    local path="$1"

    [[ -n "$path" ]] || return 0

    if ((optDryRun == 1)); then
        logInfo "[dry-run] remove $path"
        summaryAddSystem "clean: $path"
        return 0
    fi

    if [[ -e "$path" ]]; then
        rm -rf -- "$path" \
            || die "Could not remove: $path" "$afiExitError"
        logInfo "Removed $path"
    fi
    summaryAddSystem "clean: $path"
    stateJournal "clean" "removed" "$path"
}

# A manifest in the work directory is only a copy: the authoritative one lives in
# the installation directory and, after an uninstall, in $afiStateHome/uninstalled.
# Warn only when removing the copy would actually lose the record.
function cleanWarnLostManifests {
    local file id archive installDir action
    local -a pending=()

    [[ -d "$afiManifestDir" ]] || return 0
    ((optDryRun == 1)) && return 0

    for file in "$afiManifestDir"/*.manifest; do
        [[ -f "$file" ]] || continue
        id="$(basename -- "$file" .manifest)"
        archive="$afiStateHome/uninstalled/$id.manifest"
        [[ -f "$archive" ]] && continue

        installDir="$(sed -n 's/^installDir=//p' "$file" 2>/dev/null | head -n1)"
        [[ -n "$installDir" && -f "$installDir/.installer/manifest" ]] && continue

        mapfile -t pending < <(sed -n 's/^pending\.[0-9]*=//p' "$file" 2>/dev/null)
        if ((${#pending[@]} > 0)); then
            logWarn "Removing $(basename -- "$file") loses ${#pending[@]} pending undo action(s):"
            for action in "${pending[@]}"; do
                logWarn "  - $action"
            done
        else
            logWarn "Removing $(basename -- "$file") loses the last record of that installation."
        fi
    done
}

function cleanRun {
    local scope="${optCleanScope:-all}"
    local targets=()
    local manifestRequested=0

    case "$scope" in
        artifacts)
            targets+=("$afiWineSourceDir" "$afiWineBuildDir" \
                "$afiProtonSourceDir" "$afiProtonBuildDir")
            ;;
        cache)
            targets+=("$afiDownloadDir")
            ;;
        logs)
            targets+=("$afiLogDir" "$afiReportDir")
            manifestRequested=1
            ;;
        all)
            targets+=("$afiWineSourceDir" "$afiWineBuildDir" \
                "$afiProtonSourceDir" "$afiProtonBuildDir" \
                "$afiDownloadDir" "$afiLogDir" "$afiReportDir")
            manifestRequested=1
            ;;
        *)
            die "Invalid clean scope: $scope" "$afiExitUsage"
            ;;
    esac

    if ((optDryRun == 0 && optYes == 0)); then
        if ! askYesNo "Remove the selected work artifacts and caches?" "no"; then
            summaryAddNote "Clean cancelled."
            return 0
        fi
    fi

    for path in "${targets[@]}"; do
        cleanPath "$path"
    done

    # Manifests go last: everything above may still need to read them.
    if ((manifestRequested == 1)); then
        cleanWarnLostManifests
        cleanPath "$afiManifestDir"
    fi

    logSuccess "Cleanup completed."
}

# shellcheck shell=bash
# shellcheck disable=SC2154
# shellcheck disable=SC2034
#
# Platform detection and work-directory validation.
#

platformId=""
platformVersionId=""
platformName=""
platformCodename=""
platformUbuntuCodename=""
platformIdLike=""
platformArch=""
platformSupportLevel=""
platformSupportLabel=""
platformWinehqSuite=""
platformAptAvailable=0

function platformLoadOsRelease {
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        . /etc/os-release
    fi

    platformId="${ID:-unknown}"
    platformVersionId="${VERSION_ID:-}"
    platformName="${PRETTY_NAME:-${NAME:-unknown}}"
    platformCodename="${VERSION_CODENAME:-}"
    platformUbuntuCodename="${UBUNTU_CODENAME:-}"
    platformIdLike="${ID_LIKE:-}"
}

function platformDetect {
    platformLoadOsRelease
    platformArch="$(uname -m 2>/dev/null || printf 'unknown')"

    if command -v apt-get >/dev/null 2>&1; then
        platformAptAvailable=1
    fi

    if ((platformAptAvailable == 0)); then
        die "Unsupported system: apt-get is not available on $platformName." \
            "$afiExitUnsupported" \
            "This installer supports apt-based Ubuntu systems only."
    fi

    if [[ "$platformId" == "ubuntu" ]] \
        && [[ " ${afiSupportedUbuntuVersions[*]} " == *" $platformVersionId "* ]]; then
        platformSupportLevel="supported"
        platformSupportLabel="supported"
        case "$platformVersionId" in
            22.04) platformWinehqSuite="jammy" ;;
            24.04) platformWinehqSuite="noble" ;;
        esac
    elif [[ "${platformIdLike,,}" == *ubuntu* ]] \
        || [[ "$platformId" =~ ^(linuxmint|pop|zorin|elementary)$ ]]; then
        platformSupportLevel="warn"
        platformSupportLabel="Ubuntu derivative (not officially supported)"
        summaryAddWarning \
            "Ubuntu derivative detected ($platformName). Not officially supported; continuing best-effort."
        if [[ "$platformUbuntuCodename" == "jammy" ]]; then
            platformWinehqSuite="jammy"
        elif [[ "$platformUbuntuCodename" == "noble" ]]; then
            platformWinehqSuite="noble"
        fi
    else
        platformSupportLevel="warn"
        platformSupportLabel="apt-based system (not officially supported)"
        summaryAddWarning \
            "Unsupported apt-based system detected ($platformName). Not officially supported; continuing best-effort."
    fi

    if [[ "$platformArch" != "x86_64" ]]; then
        summaryAddWarning \
            "Architecture $platformArch detected. This installer targets x86_64."
    fi
}

function platformPrintBanner {
    local warning

    logInfo "$afiName $afiVersion"
    logInfo "Command: $commandName"
    logInfo "Platform: $platformName [$platformSupportLabel]"
    logInfo "Work directory: $afiWorkDir"
    logInfo "Install directory: $afiInstallDir"
    logInfo "Runtime directory: $afiRuntimeDir"

    if [[ "$commandName" == "install" ]]; then
        logInfo "Runtime: $optRuntime"
        if [[ "$optRuntime" == "proton" ]]; then
            logInfo "Proton build: $optProtonVersion"
        fi
    elif [[ "$commandName" == "build" ]]; then
        logInfo "Build target: $optBuildTarget ($optBuildMode)"
    fi

    if ((${#afiSummaryWarnings[@]} > 0)); then
        for warning in "${afiSummaryWarnings[@]}"; do
            logWarn "$warning"
        done
    fi
}

function platformValidateWorkdir {
    local checkDir="$afiWorkDir"

    if [[ "$afiWorkDir" == "/" ]]; then
        die "The filesystem root cannot be used as the work directory." \
            "$afiExitUsage" \
            "Select a regular directory with --work-dir."
    fi

    if [[ -e "$afiWorkDir" && ! -d "$afiWorkDir" ]]; then
        die "The work directory path exists but is not a directory: $afiWorkDir" \
            "$afiExitError"
    fi

    while [[ ! -d "$checkDir" && "$checkDir" != "/" ]]; do
        checkDir="$(dirname -- "$checkDir")"
    done

    if [[ ! -w "$checkDir" ]]; then
        die "The work directory is not writable: $afiWorkDir" \
            "$afiExitError" \
            "Choose another directory with --work-dir."
    fi

    if [[ "${afiWorkDir%/}" == "${HOME%/}" ]]; then
        summaryAddWarning \
            "The work directory is your home directory: $afiWorkDir"
        logWarn "The work directory is your home directory."

        if ((optYes == 0)); then
            if ! askYesNo "Use your home directory as the work directory?" "no"; then
                afiSummaryResult="cancelled"
                summaryAddNote "Cancelled: refusing to use the home directory as work directory."
                exit "$afiExitOk"
            fi
        else
            logWarn "Continuing because --yes was given."
        fi
    fi
}

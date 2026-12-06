# shellcheck shell=bash
# shellcheck disable=SC2154
# shellcheck disable=SC2034
#
# Main dispatch.
#

function main {
    cliParse "$@"

    if ((optHelp == 1)); then
        cliUsage
        return 0
    fi

    if ((optVersion == 1)); then
        printf '%s %s\n' "$afiName" "$afiVersion"
        return 0
    fi

    cliValidate
    cliResolvePaths

    if ((optJson == 1)); then
        optQuiet=1
    fi

    uiInit
    summaryStart "$commandName"

    platformDetect
    if [[ "$commandName" != "show-changes" ]]; then
        platformPrintBanner
    fi

    if [[ "$commandName" != "status" && "$commandName" != "doctor" \
        && "$commandName" != "show-changes" ]]; then
        platformValidateWorkdir
        stateInit
    fi

    case "$commandName" in
        install)
            installRun
            ;;
        uninstall)
            uninstallRun
            ;;
        build)
            buildRun
            ;;
        status)
            statusRun
            ;;
        show-changes)
            changesRun
            ;;
        doctor)
            doctorRun
            ;;
        clean)
            cleanRun
            ;;
        *)
            cliUsageError "Unknown command: $commandName"
            ;;
    esac
}

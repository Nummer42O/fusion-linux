# shellcheck shell=bash
# shellcheck disable=SC2154
# shellcheck disable=SC2034
#
# UI, logging, prompts, progress and the always-on summary.
#

afiUseColor=0
afiColorReset=""
afiColorRed=""
afiColorYellow=""
afiColorGreen=""
afiColorBlue=""

afiSummaryArmed=0
afiSummaryPrinted=0
afiSummaryStart=0
afiSummaryTimestamp=""
afiSummaryCommand=""
afiSummaryResult=""
afiSummaryFailure=""
afiSummaryExitCode=""
afiSummarySteps=()
afiSummaryWarnings=()
afiSummaryNotes=()
afiSummaryFilesCreated=()
afiSummaryFilesModified=()
afiSummaryFilesRemoved=()
afiSummaryPackagesInstalled=()
afiSummaryPackagesRemoved=()
afiSummarySystemChanges=()
afiSummaryArtifacts=()

afiStepIndex=0
afiStepTotal=0
afiStepCurrentName=""
afiStepCurrentStart=0

function uiInit {
    if [[ -t 1 && -z "${NO_COLOR:-}" && ${optNoColor:-0} -eq 0 ]]; then
        afiUseColor=1
        afiColorRed=$'\033[0;31m'
        afiColorYellow=$'\033[0;33m'
        afiColorGreen=$'\033[0;32m'
        afiColorBlue=$'\033[0;36m'
        afiColorReset=$'\033[0m'
    fi

    if [[ -n "${afiLogFile:-}" ]]; then
        if ! mkdir -p -- "$(dirname -- "$afiLogFile")" 2>/dev/null; then
            afiLogFile=""
        fi
    fi
}

function logLine {
    local level="$1"
    shift
    local message="$*"
    local label="$level"
    local color=""
    local fd=1
    local timestamp

    case "$level" in
        DEBUG)
            [[ ${optVerbose:-0} -eq 1 ]] || return 0
            color="$afiColorBlue"
            ;;
        INFO)
            [[ ${optQuiet:-0} -eq 1 ]] && return 0
            ;;
        SUCCESS)
            [[ ${optQuiet:-0} -eq 1 ]] && return 0
            color="$afiColorGreen"
            label="OK"
            ;;
        WARN)
            color="$afiColorYellow"
            label="WARN"
            fd=2
            ;;
        ERROR)
            color="$afiColorRed"
            label="ERROR"
            fd=2
            ;;
    esac

    timestamp="$(date +%H:%M:%S)"

    if [[ -n "${afiLogFile:-}" ]]; then
        printf '%s [%s] %s\n' "$timestamp" "$label" "$message" \
            >>"$afiLogFile" 2>/dev/null || true
    fi

    if [[ "$fd" -eq 2 ]]; then
        printf '%s%s [%s] %s%s\n' \
            "$color" "$timestamp" "$label" "$message" "$afiColorReset" >&2
    else
        printf '%s%s [%s] %s%s\n' \
            "$color" "$timestamp" "$label" "$message" "$afiColorReset"
    fi
}

function logDebug { logLine DEBUG "$@"; }
function logInfo { logLine INFO "$@"; }
function logSuccess { logLine SUCCESS "$@"; }
function logWarn { logLine WARN "$@"; }
function logError { logLine ERROR "$@"; }

function summaryAddWarning {
    local warning="$1"
    local existing

    for existing in "${afiSummaryWarnings[@]}"; do
        [[ "$existing" == "$warning" ]] && return 0
    done
    afiSummaryWarnings+=("$warning")
}

function summaryAddNote {
    local note="$1"
    local existing

    for existing in "${afiSummaryNotes[@]}"; do
        [[ "$existing" == "$note" ]] && return 0
    done
    afiSummaryNotes+=("$note")
}

function summaryArrayContains {
    local arrayName="$1"
    local value="$2"
    local -n arrayRef="$arrayName"
    local item

    for item in "${arrayRef[@]}"; do
        [[ "$item" == "$value" ]] && return 0
    done
    return 1
}

function summaryArrayRemove {
    local arrayName="$1"
    local value="$2"
    local -n arrayRef="$arrayName"
    local item
    local -a rebuilt=()

    for item in "${arrayRef[@]}"; do
        [[ "$item" == "$value" ]] || rebuilt+=("$item")
    done

    if ((${#rebuilt[@]} == 0)); then
        arrayRef=()
    else
        arrayRef=("${rebuilt[@]}")
    fi
}

function summaryAddFile {
    local action="$1"
    local path="$2"

    case "$action" in
        created)
            summaryArrayRemove "afiSummaryFilesModified" "$path"
            summaryArrayRemove "afiSummaryFilesRemoved" "$path"
            if ! summaryArrayContains "afiSummaryFilesCreated" "$path"; then
                afiSummaryFilesCreated+=("$path")
            fi
            ;;
        modified)
            summaryArrayRemove "afiSummaryFilesCreated" "$path"
            summaryArrayRemove "afiSummaryFilesRemoved" "$path"
            if ! summaryArrayContains "afiSummaryFilesModified" "$path"; then
                afiSummaryFilesModified+=("$path")
            fi
            ;;
        removed)
            summaryArrayRemove "afiSummaryFilesCreated" "$path"
            summaryArrayRemove "afiSummaryFilesModified" "$path"
            if ! summaryArrayContains "afiSummaryFilesRemoved" "$path"; then
                afiSummaryFilesRemoved+=("$path")
            fi
            ;;
        *) return 0 ;;
    esac
}

function summaryAddPackage {
    local action="$1"
    local name="$2"

    case "$action" in
        installed)
            if ! summaryArrayContains "afiSummaryPackagesInstalled" "$name"; then
                afiSummaryPackagesInstalled+=("$name")
            fi
            ;;
        removed)
            if ! summaryArrayContains "afiSummaryPackagesRemoved" "$name"; then
                afiSummaryPackagesRemoved+=("$name")
            fi
            ;;
        *) return 0 ;;
    esac
}

function summaryAddSystem {
    local detail="$1"

    if ! summaryArrayContains "afiSummarySystemChanges" "$detail"; then
        afiSummarySystemChanges+=("$detail")
    fi
}

function summaryAddArtifact {
    local path="$1"

    if ! summaryArrayContains "afiSummaryArtifacts" "$path"; then
        afiSummaryArtifacts+=("$path")
    fi
}

function die {
    local message="$1"
    local code="${2:-$afiExitError}"
    local hint="${3-}"

    logError "$message"
    if [[ -n "$hint" ]]; then
        logError "Hint: $hint"
    fi

    afiSummaryResult="failed"
    afiSummaryFailure="$message"
    exit "$code"
}

function notImplemented {
    local feature="$1"
    local phase="$2"

    die "$feature is not implemented yet ($phase)." \
        "$afiExitNotImplemented" \
        "Continue with the phased implementation."
}

function jsonEscape {
    local value="$1"

    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//$'\n'/\\n}"
    value="${value//$'\r'/\\r}"
    value="${value//$'\t'/\\t}"
    printf '%s' "$value"
}

function askYesNo {
    local prompt="$1"
    local default="${2:-no}"
    local answer=""
    local suffix="[y/N]"

    if (( optYes )); then
        logDebug "Auto-confirmed: $prompt"
        return 0
    fi

    if [[ ! -t 0 ]]; then
        die "A confirmation is required but stdin is not a terminal: $prompt" \
            "$afiExitUsage" \
            "Use --yes for non-interactive runs."
    fi

    [[ "$default" == "yes" ]] && suffix="[Y/n]"
    read -r -p "$prompt $suffix " answer || true
    [[ -z "$answer" ]] && answer="$default"

    [[ "$answer" =~ ^[Yy]([Ee][Ss])?$ ]]
}

function askMenu {
    local prompt="$1"
    local default="$2"
    shift 2
    local options=("$@")
    local index
    local answer=""

    if (( optYes )); then
        printf '%s' "$default"
        return 0
    fi

    for index in "${!options[@]}"; do
        printf '  %d) %s\n' "$((index + 1))" "${options[$index]}"
    done

    if [[ ! -t 0 ]]; then
        die "A selection is required but stdin is not a terminal: $prompt" \
            "$afiExitUsage" \
            "Use --yes and the corresponding command line option."
    fi

    read -r -p "$prompt [$default] " answer || true
    [[ -z "$answer" ]] && answer="$default"

    if [[ ! "$answer" =~ ^[0-9]+$ ]] \
        || (( answer < 1 || answer > ${#options[@]} )); then
        logError "Invalid selection."
        return 1
    fi

    printf '%s' "${options[$((answer - 1))]}"
}

function summaryStart {
    afiSummaryCommand="$1"
    afiSummaryTimestamp="$(date +%Y%m%d-%H%M%S)"
    afiSummaryStart="$(date +%s)"
    afiSummaryResult=""
    afiSummaryFailure=""
    afiSummaryExitCode=""
    afiSummarySteps=()
    afiSummaryWarnings=()
    afiSummaryNotes=()
    afiSummaryFilesCreated=()
    afiSummaryFilesModified=()
    afiSummaryFilesRemoved=()
    afiSummaryPackagesInstalled=()
    afiSummaryPackagesRemoved=()
    afiSummarySystemChanges=()
    afiSummaryArtifacts=()
    afiSummaryPrinted=0
    afiStepIndex=0
    afiStepTotal=0
    afiStepCurrentName=""
    afiStepCurrentStart=0

    case "$afiSummaryCommand" in
        install|uninstall|build|clean)
            afiSummaryArmed=1
            ;;
        *)
            afiSummaryArmed=0
            ;;
    esac

    if [[ "$afiSummaryCommand" == "clean" ]]; then
        afiReportFile=""
    elif [[ -n "${afiReportDir:-}" ]]; then
        afiReportFile="$afiReportDir/${afiSummaryTimestamp}-${afiSummaryCommand}.txt"
    else
        afiReportFile=""
    fi
}

function summaryElapsed {
    local now
    now="$(date +%s)"
    printf '%s' "$((now - afiSummaryStart))"
}

function summaryRenderList {
    local title="$1"
    local arrayName="$2"
    local mode="$3"
    local -n listRef="$arrayName"
    local item
    local count=${#listRef[@]}

    if [[ "$mode" == "full" ]]; then
        if ((count > 0)); then
            printf '%s:\n' "$title"
            for item in "${listRef[@]}"; do
                printf '  - %s\n' "$item"
            done
        else
            printf '%s: none\n' "$title"
        fi
    else
        printf '%s: %d\n' "$title" "$count"
    fi
}

function summaryRenderText {
    local mode="${1:-brief}"
    local result="${afiSummaryResult:-unknown}"
    local exitCode="${afiSummaryExitCode:-?}"
    local platform="${platformName:-unknown}"
    local support="${platformSupportLabel:-unknown}"
    local step
    local warning
    local note

    printf '%s %s\n' "$afiName" "$afiVersion"
    printf -- '----------------------------------------\n'
    printf 'Command: %s\n' "${afiSummaryCommand:-none}"
    printf 'Result: %s\n' "$result"
    printf 'Exit code: %s\n' "$exitCode"
    printf 'Elapsed: %ss\n' "$(summaryElapsed)"
    printf 'Platform: %s\n' "$platform"
    printf 'Support: %s\n' "$support"
    printf 'Work dir: %s\n' "${afiWorkDir:-unset}"
    printf 'Install dir: %s\n' "${afiInstallDir:-unset}"
    printf 'Runtime dir: %s\n' "${afiRuntimeDir:-unset}"
    printf 'State dir: %s\n' "${afiStateHome:-unset}"
    printf 'Journal: %s\n' "${afiCurrentJournal:-unset}"

    if [[ -n "${afiRunId:-}" ]]; then
        printf 'Run ID: %s\n' "$afiRunId"
    fi
    if [[ -n "${afiInstallId:-}" ]]; then
        printf 'Install ID: %s\n' "$afiInstallId"
    fi

    if [[ "$afiSummaryCommand" == "install" ]]; then
        printf 'Runtime: %s\n' "${optRuntime:-unknown}"
        if [[ "${optRuntime:-}" == "proton" ]]; then
            printf 'Proton build: %s\n' "${optProtonVersion:-unknown}"
        fi
    elif [[ "$afiSummaryCommand" == "build" ]]; then
        printf 'Build target: %s\n' "${optBuildTarget:-unknown}"
    fi

    if [[ -n "$afiSummaryFailure" ]]; then
        printf 'Failure: %s\n' "$afiSummaryFailure"
    fi

    if ((${#afiSummarySteps[@]} > 0)); then
        printf 'Steps:\n'
        for step in "${afiSummarySteps[@]}"; do
            printf '  - %s\n' "$step"
        done
    else
        printf 'Steps: none\n'
    fi

    if ((${#afiSummaryWarnings[@]} > 0)); then
        printf 'Warnings:\n'
        for warning in "${afiSummaryWarnings[@]}"; do
            printf '  - %s\n' "$warning"
        done
    else
        printf 'Warnings: none\n'
    fi

    if ((${#afiSummaryNotes[@]} > 0)); then
        printf 'Notes:\n'
        for note in "${afiSummaryNotes[@]}"; do
            printf '  - %s\n' "$note"
        done
    fi

    summaryRenderList "Files created" "afiSummaryFilesCreated" "$mode"
    summaryRenderList "Files modified" "afiSummaryFilesModified" "$mode"
    summaryRenderList "Files removed" "afiSummaryFilesRemoved" "$mode"
    summaryRenderList "Packages installed" "afiSummaryPackagesInstalled" "$mode"
    summaryRenderList "Packages removed" "afiSummaryPackagesRemoved" "$mode"
    summaryRenderList "System changes" "afiSummarySystemChanges" "$mode"
    summaryRenderList "Artifacts" "afiSummaryArtifacts" "$mode"

    if [[ ${optDryRun:-0} -eq 1 ]]; then
        printf 'Mode: dry-run\n'
    fi
}

function summaryWriteReport {
    local content="$1"

    [[ -n "${afiReportFile:-}" ]] || return 0
    (( optDryRun )) && return 0

    if ! mkdir -p -- "$afiReportDir" 2>/dev/null; then
        afiReportFile=""
        return 0
    fi

    if ! printf '%s\n' "$content" >"$afiReportFile" 2>/dev/null; then
        afiReportFile=""
    fi
}

function summaryOnExit {
    local status="$1"

    trap - EXIT
    set +e
    stateUnlock 2>/dev/null || true

    if ((afiSummaryPrinted == 1)) || ((afiSummaryArmed == 0)); then
        return 0
    fi
    afiSummaryPrinted=1
    afiSummaryExitCode="$status"

    if ((status == 130 || status == 143)); then
        afiSummaryResult="interrupted"
    elif [[ -z "$afiSummaryResult" ]]; then
        if ((status == 0)); then
            afiSummaryResult="success"
        else
            afiSummaryResult="failed"
        fi
    fi

    if [[ "$afiSummaryResult" == "failed" && -z "$afiSummaryFailure" ]]; then
        afiSummaryFailure="Command failed with exit code $status"
    fi

    if ((optDryRun == 1)) && ((status == 0)) \
        && [[ "$afiSummaryResult" == "success" ]]; then
        afiSummaryResult="dry-run"
    fi

    if declare -F stateFinish >/dev/null 2>&1; then
        stateFinish "$status" || true
    fi

    local brief full
    brief="$(summaryRenderText brief)"
    full="$(summaryRenderText full)"

    printf '\n'
    if ((optVerbose == 1)); then
        printf '%s\n' "$full"
    else
        printf '%s\n' "$brief"
    fi
    summaryWriteReport "$full"

    if ((optDryRun == 1)); then
        printf 'Report: not written (dry-run)\n'
    elif [[ -n "${afiReportFile:-}" ]]; then
        printf 'Report: %s\n' "$afiReportFile"
    fi

    return 0
}

function stepBegin {
    afiStepTotal="$1"
    afiStepCurrentName="$2"
    afiStepIndex=$((afiStepIndex + 1))
    afiStepCurrentStart="$(date +%s)"
    logInfo "[$afiStepIndex/$afiStepTotal] $afiStepCurrentName ..."
}

function stepEnd {
    local status="${1:-ok}"
    local duration=0

    if [[ -n "${afiStepCurrentStart:-}" ]]; then
        duration=$(( $(date +%s) - afiStepCurrentStart ))
    fi

    afiSummarySteps+=("${afiStepCurrentName}|${status}|${duration}s")

    case "$status" in
        ok) logSuccess "$afiStepCurrentName (${duration}s)" ;;
        skip) logInfo "$afiStepCurrentName skipped (${duration}s)" ;;
        fail) logError "$afiStepCurrentName failed (${duration}s)" ;;
    esac
}

function runCmd {
    local description="$1"
    shift
    [[ "${1:-}" == "--" ]] && shift

    if ((optDryRun == 1)); then
        logInfo "[dry-run] $description"
        return 0
    fi

    logDebug "Executing: $*"
    if "$@"; then
        return 0
    else
        local rc=$?
        die "$description failed (exit $rc)." "$afiExitError" \
            "See the command output above."
    fi
}

function asRoot {
    if ((EUID == 0)); then
        if ((optDryRun == 1)); then
            logInfo "[dry-run] root: $*"
            return 0
        fi
        "$@"
        return $?
    fi

    if ! command -v sudo >/dev/null 2>&1; then
        die "Root privileges are required but sudo is not available." \
            "$afiExitError" \
            "Install sudo or run the command as root."
    fi

    if ((optDryRun == 1)); then
        logInfo "[dry-run] sudo $*"
        return 0
    fi

    sudo "$@"
}

function ensureDir {
    local dir="$1"

    if ((optDryRun == 1)); then
        logDebug "[dry-run] mkdir -p $dir"
        return 0
    fi

    mkdir -p -- "$dir"
}

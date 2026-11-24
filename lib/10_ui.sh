# shellcheck shell=bash
# shellcheck disable=SC2034
#
# UI, logging, prompts, progress and the always-on summary.
#

AFI_USE_COLOR=0
AFI_C_RESET=""
AFI_C_RED=""
AFI_C_YELLOW=""
AFI_C_GREEN=""
AFI_C_BLUE=""

AFI_SUMMARY_ARMED=0
AFI_SUMMARY_PRINTED=0
AFI_SUMMARY_START=0
AFI_SUMMARY_TIMESTAMP=""
AFI_SUMMARY_COMMAND=""
AFI_SUMMARY_RESULT=""
AFI_SUMMARY_FAILURE=""
AFI_SUMMARY_EXIT_CODE=""
AFI_SUMMARY_STEPS=()
AFI_SUMMARY_WARNINGS=()
AFI_SUMMARY_NOTES=()

AFI_STEP_INDEX=0
AFI_STEP_TOTAL=0
AFI_STEP_CURRENT_NAME=""
AFI_STEP_CURRENT_START=0

ui_init() {
    if [[ -t 1 && -z "${NO_COLOR:-}" && ${OPT_NO_COLOR:-0} -eq 0 ]]; then
        AFI_USE_COLOR=1
        AFI_C_RED=$'\033[0;31m'
        AFI_C_YELLOW=$'\033[0;33m'
        AFI_C_GREEN=$'\033[0;32m'
        AFI_C_BLUE=$'\033[0;36m'
        AFI_C_RESET=$'\033[0m'
    fi

    if [[ -n "${AFI_LOG_FILE:-}" ]]; then
        if ! mkdir -p -- "$(dirname -- "$AFI_LOG_FILE")" 2>/dev/null; then
            AFI_LOG_FILE=""
        fi
    fi
}

log_line() {
    local level="$1"
    shift
    local message="$*"
    local label="$level"
    local color=""
    local fd=1
    local timestamp

    case "$level" in
        DEBUG)
            [[ ${OPT_VERBOSE:-0} -eq 1 ]] || return 0
            color="$AFI_C_BLUE"
            ;;
        INFO)
            [[ ${OPT_QUIET:-0} -eq 1 ]] && return 0
            ;;
        SUCCESS)
            [[ ${OPT_QUIET:-0} -eq 1 ]] && return 0
            color="$AFI_C_GREEN"
            label="OK"
            ;;
        WARN)
            color="$AFI_C_YELLOW"
            label="WARN"
            fd=2
            ;;
        ERROR)
            color="$AFI_C_RED"
            label="ERROR"
            fd=2
            ;;
    esac

    timestamp="$(date +%H:%M:%S)"

    if [[ -n "${AFI_LOG_FILE:-}" ]]; then
        printf '%s [%s] %s\n' "$timestamp" "$label" "$message" \
            >>"$AFI_LOG_FILE" 2>/dev/null || true
    fi

    if [[ "$fd" -eq 2 ]]; then
        printf '%s%s [%s] %s%s\n' \
            "$color" "$timestamp" "$label" "$message" "$AFI_C_RESET" >&2
    else
        printf '%s%s [%s] %s%s\n' \
            "$color" "$timestamp" "$label" "$message" "$AFI_C_RESET"
    fi
}

log_debug() { log_line DEBUG "$@"; }
log_info() { log_line INFO "$@"; }
log_success() { log_line SUCCESS "$@"; }
log_warn() { log_line WARN "$@"; }
log_error() { log_line ERROR "$@"; }

summary_add_warning() {
    local warning="$1"
    local existing

    for existing in "${AFI_SUMMARY_WARNINGS[@]-}"; do
        [[ "$existing" == "$warning" ]] && return 0
    done
    AFI_SUMMARY_WARNINGS+=("$warning")
}

summary_add_note() {
    local note="$1"
    local existing

    for existing in "${AFI_SUMMARY_NOTES[@]-}"; do
        [[ "$existing" == "$note" ]] && return 0
    done
    AFI_SUMMARY_NOTES+=("$note")
}

die() {
    local message="$1"
    local code="${2:-$AFI_EXIT_ERROR}"
    local hint="${3-}"

    log_error "$message"
    if [[ -n "$hint" ]]; then
        log_error "Hint: $hint"
    fi

    AFI_SUMMARY_RESULT="failed"
    AFI_SUMMARY_FAILURE="$message"
    exit "$code"
}

not_implemented() {
    local feature="$1"
    local phase="$2"

    die "$feature is not implemented yet ($phase)." \
        "$AFI_EXIT_NOT_IMPLEMENTED" \
        "Continue with the phased implementation."
}

json_escape() {
    local value="$1"

    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//$'\n'/\\n}"
    value="${value//$'\r'/\\r}"
    value="${value//$'\t'/\\t}"
    printf '%s' "$value"
}

ask_yes_no() {
    local prompt="$1"
    local default="${2:-no}"
    local answer=""
    local suffix="[y/N]"

    if (( OPT_YES )); then
        log_debug "Auto-confirmed: $prompt"
        return 0
    fi

    if [[ ! -t 0 ]]; then
        die "A confirmation is required but stdin is not a terminal: $prompt" \
            "$AFI_EXIT_USAGE" \
            "Use --yes for non-interactive runs."
    fi

    [[ "$default" == "yes" ]] && suffix="[Y/n]"
    read -r -p "$prompt $suffix " answer || true
    [[ -z "$answer" ]] && answer="$default"

    [[ "$answer" =~ ^[Yy]([Ee][Ss])?$ ]]
}

ask_menu() {
    local prompt="$1"
    local default="$2"
    shift 2
    local options=("$@")
    local index
    local answer=""

    if (( OPT_YES )); then
        printf '%s' "$default"
        return 0
    fi

    for index in "${!options[@]}"; do
        printf '  %d) %s\n' "$((index + 1))" "${options[$index]}"
    done

    if [[ ! -t 0 ]]; then
        die "A selection is required but stdin is not a terminal: $prompt" \
            "$AFI_EXIT_USAGE" \
            "Use --yes and the corresponding command line option."
    fi

    read -r -p "$prompt [$default] " answer || true
    [[ -z "$answer" ]] && answer="$default"

    if [[ ! "$answer" =~ ^[0-9]+$ ]] \
        || (( answer < 1 || answer > ${#options[@]} )); then
        log_error "Invalid selection."
        return 1
    fi

    printf '%s' "${options[$((answer - 1))]}"
}

summary_start() {
    AFI_SUMMARY_COMMAND="$1"
    AFI_SUMMARY_TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
    AFI_SUMMARY_START="$(date +%s)"
    AFI_SUMMARY_RESULT=""
    AFI_SUMMARY_FAILURE=""
    AFI_SUMMARY_EXIT_CODE=""
    AFI_SUMMARY_STEPS=()
    AFI_SUMMARY_WARNINGS=()
    AFI_SUMMARY_NOTES=()
    AFI_SUMMARY_PRINTED=0

    case "$AFI_SUMMARY_COMMAND" in
        install|uninstall|build|clean)
            AFI_SUMMARY_ARMED=1
            ;;
        *)
            AFI_SUMMARY_ARMED=0
            ;;
    esac

    if [[ -n "${AFI_REPORT_DIR:-}" ]]; then
        AFI_REPORT_FILE="$AFI_REPORT_DIR/${AFI_SUMMARY_TIMESTAMP}-${AFI_SUMMARY_COMMAND}.txt"
    else
        AFI_REPORT_FILE=""
    fi
}

summary_elapsed() {
    local now
    now="$(date +%s)"
    printf '%s' "$((now - AFI_SUMMARY_START))"
}

summary_render_text() {
    local result="${AFI_SUMMARY_RESULT:-unknown}"
    local exit_code="${AFI_SUMMARY_EXIT_CODE:-?}"
    local platform="${PLATFORM_NAME:-unknown}"
    local support="${PLATFORM_SUPPORT_LABEL:-unknown}"
    local step
    local warning
    local note

    printf '%s %s\n' "$AFI_NAME" "$AFI_VERSION"
    printf -- '----------------------------------------\n'
    printf 'Command: %s\n' "${AFI_SUMMARY_COMMAND:-none}"
    printf 'Result: %s\n' "$result"
    printf 'Exit code: %s\n' "$exit_code"
    printf 'Elapsed: %ss\n' "$(summary_elapsed)"
    printf 'Platform: %s\n' "$platform"
    printf 'Support: %s\n' "$support"
    printf 'Work dir: %s\n' "${AFI_WORK_DIR:-unset}"
    printf 'Install dir: %s\n' "${AFI_INSTALL_DIR:-unset}"
    printf 'Runtime dir: %s\n' "${AFI_RUNTIME_DIR:-unset}"
    printf 'State dir: %s\n' "${AFI_STATE_HOME:-unset}"

    if [[ "$AFI_SUMMARY_COMMAND" == "install" ]]; then
        printf 'Runtime: %s\n' "${OPT_RUNTIME:-unknown}"
        if [[ "${OPT_RUNTIME:-}" == "proton" ]]; then
            printf 'Proton build: %s\n' "${OPT_PROTON_VERSION:-unknown}"
        fi
    elif [[ "$AFI_SUMMARY_COMMAND" == "build" ]]; then
        printf 'Build target: %s\n' "${OPT_BUILD_TARGET:-unknown}"
    fi

    if [[ -n "$AFI_SUMMARY_FAILURE" ]]; then
        printf 'Failure: %s\n' "$AFI_SUMMARY_FAILURE"
    fi

    if ((${#AFI_SUMMARY_STEPS[@]} > 0)); then
        printf 'Steps:\n'
        for step in "${AFI_SUMMARY_STEPS[@]}"; do
            printf '  - %s\n' "$step"
        done
    else
        printf 'Steps: none\n'
    fi

    if ((${#AFI_SUMMARY_WARNINGS[@]} > 0)); then
        printf 'Warnings:\n'
        for warning in "${AFI_SUMMARY_WARNINGS[@]}"; do
            printf '  - %s\n' "$warning"
        done
    else
        printf 'Warnings: none\n'
    fi

    if ((${#AFI_SUMMARY_NOTES[@]} > 0)); then
        printf 'Notes:\n'
        for note in "${AFI_SUMMARY_NOTES[@]}"; do
            printf '  - %s\n' "$note"
        done
    fi

    printf 'Files changed: none recorded\n'
    printf 'Packages changed: none recorded\n'

    if [[ ${OPT_DRY_RUN:-0} -eq 1 ]]; then
        printf 'Mode: dry-run\n'
    fi
}

summary_write_report() {
    local content="$1"

    [[ -n "${AFI_REPORT_FILE:-}" ]] || return 0
    (( OPT_DRY_RUN )) && return 0

    if ! mkdir -p -- "$AFI_REPORT_DIR" 2>/dev/null; then
        AFI_REPORT_FILE=""
        return 0
    fi

    if ! printf '%s\n' "$content" >"$AFI_REPORT_FILE" 2>/dev/null; then
        AFI_REPORT_FILE=""
    fi
}

summary_on_exit() {
    local status="$1"

    trap - EXIT
    set +e

    if ((AFI_SUMMARY_PRINTED == 1)) || ((AFI_SUMMARY_ARMED == 0)); then
        return 0
    fi
    AFI_SUMMARY_PRINTED=1
    AFI_SUMMARY_EXIT_CODE="$status"

    if ((status == 130 || status == 143)); then
        AFI_SUMMARY_RESULT="interrupted"
    elif [[ -z "$AFI_SUMMARY_RESULT" ]]; then
        if ((status == 0)); then
            AFI_SUMMARY_RESULT="success"
        else
            AFI_SUMMARY_RESULT="failed"
        fi
    fi

    if [[ "$AFI_SUMMARY_RESULT" == "failed" && -z "$AFI_SUMMARY_FAILURE" ]]; then
        AFI_SUMMARY_FAILURE="Command failed with exit code $status"
    fi

    if ((OPT_DRY_RUN == 1)) && ((status == 0)) \
        && [[ "$AFI_SUMMARY_RESULT" == "success" ]]; then
        AFI_SUMMARY_RESULT="dry-run"
    fi

    printf '\n'
    local content
    content="$(summary_render_text)"
    printf '%s\n' "$content"
    summary_write_report "$content"

    if ((OPT_DRY_RUN == 1)); then
        printf 'Report: not written (dry-run)\n'
    elif [[ -n "${AFI_REPORT_FILE:-}" ]]; then
        printf 'Report: %s\n' "$AFI_REPORT_FILE"
    fi

    return 0
}

step_begin() {
    AFI_STEP_TOTAL="$1"
    AFI_STEP_CURRENT_NAME="$2"
    AFI_STEP_INDEX=$((AFI_STEP_INDEX + 1))
    AFI_STEP_CURRENT_START="$(date +%s)"
    log_info "[$AFI_STEP_INDEX/$AFI_STEP_TOTAL] $AFI_STEP_CURRENT_NAME ..."
}

step_end() {
    local status="${1:-ok}"
    local duration=0

    if [[ -n "${AFI_STEP_CURRENT_START:-}" ]]; then
        duration=$(( $(date +%s) - AFI_STEP_CURRENT_START ))
    fi

    AFI_SUMMARY_STEPS+=("${AFI_STEP_CURRENT_NAME}|${status}|${duration}s")

    case "$status" in
        ok) log_success "$AFI_STEP_CURRENT_NAME (${duration}s)" ;;
        skip) log_info "$AFI_STEP_CURRENT_NAME skipped (${duration}s)" ;;
        fail) log_error "$AFI_STEP_CURRENT_NAME failed (${duration}s)" ;;
    esac
}

run_cmd() {
    local description="$1"
    shift
    [[ "${1:-}" == "--" ]] && shift

    if ((OPT_DRY_RUN == 1)); then
        log_info "[dry-run] $description"
        return 0
    fi

    log_debug "Executing: $*"
    if "$@"; then
        return 0
    else
        local rc=$?
        die "$description failed (exit $rc)." "$AFI_EXIT_ERROR" \
            "See the command output above."
    fi
}

as_root() {
    if ((EUID == 0)); then
        if ((OPT_DRY_RUN == 1)); then
            log_info "[dry-run] root: $*"
            return 0
        fi
        "$@"
        return $?
    fi

    if ! command -v sudo >/dev/null 2>&1; then
        die "Root privileges are required but sudo is not available." \
            "$AFI_EXIT_ERROR" \
            "Install sudo or run the command as root."
    fi

    if ((OPT_DRY_RUN == 1)); then
        log_info "[dry-run] sudo $*"
        return 0
    fi

    sudo "$@"
}

ensure_dir() {
    local dir="$1"

    if ((OPT_DRY_RUN == 1)); then
        log_debug "[dry-run] mkdir -p $dir"
        return 0
    fi

    mkdir -p -- "$dir"
}

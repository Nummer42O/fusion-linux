# shellcheck shell=bash
# shellcheck disable=SC2034
#
# Platform detection and work-directory validation.
#

PLATFORM_ID=""
PLATFORM_VERSION_ID=""
PLATFORM_NAME=""
PLATFORM_CODENAME=""
PLATFORM_UBUNTU_CODENAME=""
PLATFORM_ID_LIKE=""
PLATFORM_ARCH=""
PLATFORM_SUPPORT_LEVEL=""
PLATFORM_SUPPORT_LABEL=""
PLATFORM_WINEHQ_SUITE=""
PLATFORM_APT_AVAILABLE=0

platform_load_os_release() {
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        . /etc/os-release
    fi

    PLATFORM_ID="${ID:-unknown}"
    PLATFORM_VERSION_ID="${VERSION_ID:-}"
    PLATFORM_NAME="${PRETTY_NAME:-${NAME:-unknown}}"
    PLATFORM_CODENAME="${VERSION_CODENAME:-}"
    PLATFORM_UBUNTU_CODENAME="${UBUNTU_CODENAME:-}"
    PLATFORM_ID_LIKE="${ID_LIKE:-}"
}

platform_detect() {
    platform_load_os_release
    PLATFORM_ARCH="$(uname -m 2>/dev/null || printf 'unknown')"

    if command -v apt-get >/dev/null 2>&1; then
        PLATFORM_APT_AVAILABLE=1
    fi

    if ((PLATFORM_APT_AVAILABLE == 0)); then
        die "Unsupported system: apt-get is not available on $PLATFORM_NAME." \
            "$AFI_EXIT_UNSUPPORTED" \
            "This installer supports apt-based Ubuntu systems only."
    fi

    if [[ "$PLATFORM_ID" == "ubuntu" ]] \
        && [[ " ${AFI_SUPPORTED_UBUNTU_VERSIONS[*]} " == *" $PLATFORM_VERSION_ID "* ]]; then
        PLATFORM_SUPPORT_LEVEL="supported"
        PLATFORM_SUPPORT_LABEL="supported"
        case "$PLATFORM_VERSION_ID" in
            22.04) PLATFORM_WINEHQ_SUITE="jammy" ;;
            24.04) PLATFORM_WINEHQ_SUITE="noble" ;;
        esac
    elif [[ "${PLATFORM_ID_LIKE,,}" == *ubuntu* ]] \
        || [[ "$PLATFORM_ID" =~ ^(linuxmint|pop|zorin|elementary)$ ]]; then
        PLATFORM_SUPPORT_LEVEL="warn"
        PLATFORM_SUPPORT_LABEL="Ubuntu derivative (not officially supported)"
        summary_add_warning \
            "Ubuntu derivative detected ($PLATFORM_NAME). Not officially supported; continuing best-effort."
        if [[ "$PLATFORM_UBUNTU_CODENAME" == "jammy" ]]; then
            PLATFORM_WINEHQ_SUITE="jammy"
        elif [[ "$PLATFORM_UBUNTU_CODENAME" == "noble" ]]; then
            PLATFORM_WINEHQ_SUITE="noble"
        fi
    else
        PLATFORM_SUPPORT_LEVEL="warn"
        PLATFORM_SUPPORT_LABEL="apt-based system (not officially supported)"
        summary_add_warning \
            "Unsupported apt-based system detected ($PLATFORM_NAME). Not officially supported; continuing best-effort."
    fi

    if [[ "$PLATFORM_ARCH" != "x86_64" ]]; then
        summary_add_warning \
            "Architecture $PLATFORM_ARCH detected. This installer targets x86_64."
    fi
}

platform_print_banner() {
    local warning

    log_info "$AFI_NAME $AFI_VERSION"
    log_info "Command: $COMMAND"
    log_info "Platform: $PLATFORM_NAME [$PLATFORM_SUPPORT_LABEL]"
    log_info "Work directory: $AFI_WORK_DIR"
    log_info "Install directory: $AFI_INSTALL_DIR"
    log_info "Runtime directory: $AFI_RUNTIME_DIR"

    if [[ "$COMMAND" == "install" ]]; then
        log_info "Runtime: $OPT_RUNTIME"
        if [[ "$OPT_RUNTIME" == "proton" ]]; then
            log_info "Proton build: $OPT_PROTON_VERSION"
        fi
    elif [[ "$COMMAND" == "build" ]]; then
        log_info "Build target: $OPT_BUILD_TARGET ($OPT_BUILD_MODE)"
    fi

    if ((${#AFI_SUMMARY_WARNINGS[@]} > 0)); then
        for warning in "${AFI_SUMMARY_WARNINGS[@]}"; do
            log_warn "$warning"
        done
    fi
}

platform_validate_workdir() {
    local check_dir="$AFI_WORK_DIR"

    if [[ "$AFI_WORK_DIR" == "/" ]]; then
        die "The filesystem root cannot be used as the work directory." \
            "$AFI_EXIT_USAGE" \
            "Select a regular directory with --work-dir."
    fi

    if [[ -e "$AFI_WORK_DIR" && ! -d "$AFI_WORK_DIR" ]]; then
        die "The work directory path exists but is not a directory: $AFI_WORK_DIR" \
            "$AFI_EXIT_ERROR"
    fi

    while [[ ! -d "$check_dir" && "$check_dir" != "/" ]]; do
        check_dir="$(dirname -- "$check_dir")"
    done

    if [[ ! -w "$check_dir" ]]; then
        die "The work directory is not writable: $AFI_WORK_DIR" \
            "$AFI_EXIT_ERROR" \
            "Choose another directory with --work-dir."
    fi

    if [[ "${AFI_WORK_DIR%/}" == "${HOME%/}" ]]; then
        summary_add_warning \
            "The work directory is your home directory: $AFI_WORK_DIR"
        log_warn "The work directory is your home directory."

        if ((OPT_YES == 0)); then
            if ! ask_yes_no "Use your home directory as the work directory?" "no"; then
                AFI_SUMMARY_RESULT="cancelled"
                summary_add_note "Cancelled: refusing to use the home directory as work directory."
                exit "$AFI_EXIT_OK"
            fi
        else
            log_warn "Continuing because --yes was given."
        fi
    fi
}

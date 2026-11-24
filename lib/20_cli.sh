# shellcheck shell=bash
# shellcheck disable=SC2034
#
# Command line parsing and path resolution.
#

COMMAND=""

OPT_HELP=0
OPT_VERSION=0
OPT_YES=0
OPT_DRY_RUN=0
OPT_VERBOSE=0
OPT_QUIET=0
OPT_JSON=0
OPT_NO_COLOR=0
OPT_WORK_DIR=""
OPT_LOG_FILE=""
OPT_SET_DEFAULT=0

OPT_RUNTIME=""
OPT_PROTON_VERSION=""
OPT_RUNTIME_SOURCE="auto"
OPT_RUNTIME_DIR=""
OPT_INSTALL_DIR=""
OPT_EXTENSIONS=""
OPT_GPU="auto"
OPT_FIREFOX="keep"
OPT_STEAM_DIR=""
OPT_INSTALL_TO_STEAM=0
OPT_PREFIX_MODE="reuse"
OPT_WITH_SPACENAVD=0

OPT_ALL=0
OPT_PURGE=0
OPT_KEEP_PREFIX=0
OPT_REMOVE_PACKAGES=0
OPT_REMOVE_SYSTEM_CHANGES=0

OPT_BUILD_TARGET=""
OPT_BUILD_MODE="auto"
OPT_JOBS=""
OPT_BUILD_CLEAN=0

OPT_CLEAN_SCOPE=""

CLI_VALUE=""
CLI_CONSUMED=0

cli_usage() {
    cat <<'EOF'
Autodesk Fusion Installer for Linux

Usage:
  autodesk_fusion_installer_x86-64.sh <command> [options]

Commands:
  install       Install Autodesk Fusion
  uninstall     Remove an installation
  build         Build a patched Wine or Proton runtime
  status        Show installer, platform and installation status
  clean         Remove work artifacts, caches or logs

Global options:
  --work-dir DIR       Work directory (default: current directory)
  --yes                Answer all confirmations with yes
  --dry-run            Show what would be done
  --verbose            Show debug output
  --quiet              Suppress informational output
  --json               Emit machine-readable output where supported
  --no-color           Disable colored output
  --log-file FILE      Write a plain-text log to FILE
  -h, --help           Show this help
  --version            Show the installer version

install options:
  --runtime RUNTIME    wine | wine-fix | proton (default: wine)
  --proton-version V   Proton build name (default: GE-Proton11-Fusion)
  --runtime-source S   auto | prebuilt | build (default: auto)
  --runtime-dir DIR    Where the runtime is stored
  --dir DIR            Installation directory
  --extensions LIST    "all" or a comma-separated list of extensions
  --gpu GPU            auto | nvidia | amd | intel (default: auto)
  --firefox MODE       keep | deb (default: keep)
  --steam-dir DIR      Steam installation directory
  --install-to-steam   Copy the Proton runtime into compatibilitytools.d
  --reuse-prefix       Reuse an existing Wine prefix (default)
  --reinstall-prefix   Recreate the Wine prefix
  --with-spacenavd     Install and enable spacenavd
  --set-default        Make this installation the desktop/MIME default

uninstall options:
  --dir DIR            Installation to remove
  --all                Remove all registered installations
  --purge              Remove the installation directory and logs
  --keep-prefix        Keep the Wine prefix
  --remove-packages    Remove packages installed by this installer
  --remove-system-changes
                       Revert system changes recorded in the manifest

build options:
  --build-mode MODE    auto | native | container (default: auto)
  --jobs N             Parallel build jobs (default: number of CPUs)
  --clean              Remove the previous build directory first

clean options:
  --artifacts          Remove build artifacts
  --cache              Remove downloaded caches
  --logs               Remove logs and reports
  --all                Remove all of the above (default)
EOF
}

cli_usage_error() {
    printf 'Error: %s\n\n' "$*" >&2
    cli_usage >&2
    exit "$AFI_EXIT_USAGE"
}

cli_take_value() {
    local arg="$1"
    local next="${2-}"

    if [[ "$arg" == *=* ]]; then
        CLI_VALUE="${arg#*=}"
        CLI_CONSUMED=1
        return 0
    fi

    if [[ -z "$next" ]]; then
        return 1
    fi

    CLI_VALUE="$next"
    CLI_CONSUMED=2
    return 0
}

cli_parse() {
    while (($# > 0)); do
        local arg="$1"

        case "$arg" in
            -h|--help|help)
                OPT_HELP=1
                shift
                ;;
            --version)
                OPT_VERSION=1
                shift
                ;;
            install|uninstall|build|status|clean)
                if [[ -n "$COMMAND" ]]; then
                    cli_usage_error "Only one command may be specified."
                fi
                COMMAND="$arg"
                shift
                ;;
            --work-dir|--work-dir=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--work-dir requires a value."
                OPT_WORK_DIR="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --log-file|--log-file=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--log-file requires a value."
                OPT_LOG_FILE="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --yes)
                OPT_YES=1
                shift
                ;;
            --dry-run)
                OPT_DRY_RUN=1
                shift
                ;;
            --verbose|-v)
                OPT_VERBOSE=1
                shift
                ;;
            --quiet|-q)
                OPT_QUIET=1
                shift
                ;;
            --json)
                OPT_JSON=1
                shift
                ;;
            --no-color)
                OPT_NO_COLOR=1
                shift
                ;;
            --set-default)
                OPT_SET_DEFAULT=1
                shift
                ;;

            --runtime|--runtime=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--runtime requires a value."
                OPT_RUNTIME="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --proton-version|--proton-version=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--proton-version requires a value."
                OPT_PROTON_VERSION="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --runtime-source|--runtime-source=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--runtime-source requires a value."
                OPT_RUNTIME_SOURCE="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --runtime-dir|--runtime-dir=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--runtime-dir requires a value."
                OPT_RUNTIME_DIR="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --dir|--dir=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--dir requires a value."
                OPT_INSTALL_DIR="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --extensions|--extensions=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--extensions requires a value."
                OPT_EXTENSIONS="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --gpu|--gpu=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--gpu requires a value."
                OPT_GPU="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --firefox|--firefox=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--firefox requires a value."
                OPT_FIREFOX="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --steam-dir|--steam-dir=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--steam-dir requires a value."
                OPT_STEAM_DIR="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --install-to-steam)
                OPT_INSTALL_TO_STEAM=1
                shift
                ;;
            --reuse-prefix)
                OPT_PREFIX_MODE="reuse"
                shift
                ;;
            --reinstall-prefix)
                OPT_PREFIX_MODE="reinstall"
                shift
                ;;
            --with-spacenavd)
                OPT_WITH_SPACENAVD=1
                shift
                ;;
            --all)
                OPT_ALL=1
                shift
                ;;
            --purge)
                OPT_PURGE=1
                shift
                ;;
            --keep-prefix)
                OPT_KEEP_PREFIX=1
                shift
                ;;
            --remove-packages)
                OPT_REMOVE_PACKAGES=1
                shift
                ;;
            --remove-system-changes)
                OPT_REMOVE_SYSTEM_CHANGES=1
                shift
                ;;
            --build-mode|--build-mode=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--build-mode requires a value."
                OPT_BUILD_MODE="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --jobs|--jobs=*)
                cli_take_value "$arg" "${2-}" \
                    || cli_usage_error "--jobs requires a value."
                OPT_JOBS="$CLI_VALUE"
                shift "$CLI_CONSUMED"
                ;;
            --clean)
                OPT_BUILD_CLEAN=1
                shift
                ;;
            --artifacts|--cache|--logs)
                if [[ -n "$OPT_CLEAN_SCOPE" ]]; then
                    cli_usage_error "Only one clean scope may be specified."
                fi
                OPT_CLEAN_SCOPE="${arg#--}"
                shift
                ;;
            --)
                cli_usage_error "Unexpected argument: $arg"
                ;;
            wine|proton)
                if [[ "$COMMAND" == "build" && -z "$OPT_BUILD_TARGET" ]]; then
                    OPT_BUILD_TARGET="$arg"
                    shift
                else
                    cli_usage_error "Unexpected argument: $arg"
                fi
                ;;
            *)
                cli_usage_error "Unknown argument: $arg"
                ;;
        esac
    done
}

cli_validate() {
    if (( OPT_HELP || OPT_VERSION )); then
        return 0
    fi

    if [[ -z "$COMMAND" ]]; then
        cli_usage_error "No command specified. Use --help for usage."
    fi

    if (( OPT_VERBOSE && OPT_QUIET )); then
        cli_usage_error "--verbose and --quiet cannot be combined."
    fi

    case "$COMMAND" in
        install)
            OPT_RUNTIME="${OPT_RUNTIME:-wine}"
            case "$OPT_RUNTIME" in
                wine|wine-fix|proton) ;;
                *) cli_usage_error "Invalid --runtime value: $OPT_RUNTIME" ;;
            esac

            if [[ "$OPT_RUNTIME" == "proton" ]]; then
                OPT_PROTON_VERSION="${OPT_PROTON_VERSION:-$AFI_DEFAULT_PROTON_VERSION}"
                if [[ -z "$OPT_PROTON_VERSION" ]]; then
                    cli_usage_error "--proton-version must not be empty."
                fi
            elif [[ -n "$OPT_PROTON_VERSION" ]]; then
                cli_usage_error "--proton-version is only valid with --runtime proton."
            fi

            case "$OPT_RUNTIME_SOURCE" in
                auto|prebuilt|build) ;;
                *) cli_usage_error "Invalid --runtime-source value: $OPT_RUNTIME_SOURCE" ;;
            esac

            case "$OPT_GPU" in
                auto|nvidia|amd|intel) ;;
                *) cli_usage_error "Invalid --gpu value: $OPT_GPU" ;;
            esac

            case "$OPT_FIREFOX" in
                keep|deb) ;;
                *) cli_usage_error "Invalid --firefox value: $OPT_FIREFOX" ;;
            esac

            if (( OPT_INSTALL_TO_STEAM )) && [[ "$OPT_RUNTIME" != "proton" ]]; then
                cli_usage_error "--install-to-steam is only valid with --runtime proton."
            fi
            ;;
        uninstall)
            if (( OPT_ALL )) && [[ -n "$OPT_INSTALL_DIR" ]]; then
                cli_usage_error "--dir and --all cannot be combined."
            fi
            if (( OPT_PURGE && OPT_KEEP_PREFIX )); then
                cli_usage_error "--purge and --keep-prefix cannot be combined."
            fi
            ;;
        build)
            if [[ "$OPT_BUILD_TARGET" != "wine" && "$OPT_BUILD_TARGET" != "proton" ]]; then
                cli_usage_error "build requires a target: wine or proton."
            fi
            case "$OPT_BUILD_MODE" in
                auto|native|container) ;;
                *) cli_usage_error "Invalid --build-mode value: $OPT_BUILD_MODE" ;;
            esac
            ;;
        status)
            ;;
        clean)
            OPT_CLEAN_SCOPE="${OPT_CLEAN_SCOPE:-all}"
            if (( OPT_ALL )); then
                OPT_CLEAN_SCOPE="all"
            fi
            ;;
        *)
            cli_usage_error "Unknown command: $COMMAND"
            ;;
    esac

    if [[ -z "$OPT_JOBS" ]]; then
        OPT_JOBS="$(nproc 2>/dev/null || printf '1')"
    fi
    if [[ ! "$OPT_JOBS" =~ ^[1-9][0-9]*$ ]]; then
        cli_usage_error "--jobs must be a positive integer."
    fi
}

resolve_path() {
    local path="$1"
    local tilde_prefix
    tilde_prefix='~'
    tilde_prefix+='/'

    if [[ "$path" == "$tilde_prefix"* ]]; then
        path="$HOME/${path#"$tilde_prefix"}"
    fi

    if [[ -z "$path" ]]; then
        printf '%s\n' "$PWD"
        return 0
    fi

    if command -v realpath >/dev/null 2>&1; then
        realpath -m -- "$path"
    else
        printf '%s\n' "$path"
    fi
}

cli_resolve_paths() {
    AFI_WORK_DIR="$(resolve_path "${OPT_WORK_DIR:-$PWD}")"
    AFI_INSTALL_DIR="$(resolve_path "${OPT_INSTALL_DIR:-$AFI_DEFAULT_INSTALL_DIR}")"
    AFI_RUNTIME_DIR="$(resolve_path "${OPT_RUNTIME_DIR:-$AFI_INSTALL_DIR/runtime}")"
    AFI_STATE_HOME="$(resolve_path "${XDG_STATE_HOME:-$HOME/.local/state}/autodesk-fusion")"
    AFI_REGISTRY_FILE="$AFI_STATE_HOME/registry"

    AFI_REPORT_DIR="$AFI_WORK_DIR/reports"
    AFI_MANIFEST_DIR="$AFI_WORK_DIR/manifests"
    AFI_INSTALL_MANIFEST_DIR="$AFI_INSTALL_DIR/.installer"
    AFI_LOG_DIR="$AFI_WORK_DIR/logs"
    AFI_DOWNLOAD_DIR="$AFI_WORK_DIR/downloads"
    AFI_PATCH_DIR="$AFI_WORK_DIR/patches"

    AFI_WINE_SOURCE_DIR="$AFI_WORK_DIR/$AFI_WINE_SOURCE_NAME"
    AFI_WINE_BUILD_DIR="$AFI_WORK_DIR/$AFI_WINE_BUILD_NAME"
    AFI_PROTON_SOURCE_DIR="$AFI_WORK_DIR/$AFI_PROTON_SOURCE_NAME"
    AFI_PROTON_BUILD_DIR="$AFI_WORK_DIR/$AFI_PROTON_BUILD_NAME"

    if [[ -n "$OPT_LOG_FILE" ]]; then
        AFI_LOG_FILE="$(resolve_path "$OPT_LOG_FILE")"
    else
        AFI_LOG_FILE=""
    fi

    if [[ -n "$OPT_STEAM_DIR" ]]; then
        AFI_STEAM_DIR="$(resolve_path "$OPT_STEAM_DIR")"
    else
        AFI_STEAM_DIR=""
    fi
}

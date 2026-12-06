# shellcheck shell=bash
# shellcheck disable=SC2154
# shellcheck disable=SC2034
#
# Command line parsing and path resolution.
#

commandName=""

optHelp=0
optVersion=0
optYes=0
optDryRun=0
optVerbose=0
optQuiet=0
optJson=0
optNoColor=0
optWorkDir=""
optLogFile=""
optSetDefault=0
optOffline=0
optRefresh=0

optRuntime=""
optProtonVersion=""
optRuntimeSource="auto"
optRuntimeDir=""
optIdmInstaller=""
optInstallDir=""
optExtensions=""
optGpu="auto"
optFirefox="keep"
optSteamDir=""
optInstallToSteam=0
optPrefixMode="reuse"
optWithSpacenavd=0
optNoDimmer=0
optDimmer=0

optAll=0
optPurge=0
optKeepPrefix=0
optRemovePackages=0
optRemoveSystemChanges=0

optBuildTarget=""
optJobs=""
optBuildClean=0
optRemoveBuildImage=0

optCleanScope=""
optWithJournal=0
optDisablePager=0

cliValue=""
cliConsumed=0

function cliUsage {
    cat <<'EOF'
Autodesk Fusion Installer for Linux

Usage:
  autodesk_fusion_installer_x86-64.sh <command> [options]

Commands:
  install       Install Autodesk Fusion
  uninstall     Remove an installation
  build         Build a patched Wine or Proton runtime
  status        Show installer, platform and installation status
  show-changes  Show what an installation recorded, grouped and readable
  doctor        Check the environment and installation state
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
  --offline            Use cached downloads only
  --refresh            Re-download cached files
  -h, --help           Show this help
  --version            Show the installer version

install options:
  --runtime RUNTIME    wine | wine-fix | proton (default: wine)
  --proton-version V   Proton build name (default: GE-Proton11-Fusion)
  --runtime-source S   auto | prebuilt | build (default: auto)
  --runtime-dir DIR    Where the runtime is stored
  --idm-installer FILE Install this Identity Manager package instead of downloading it
  --dir DIR            Installation directory
  --extensions LIST    "all" or a comma-separated list of extensions
  --gpu GPU            auto | nvidia | amd | intel (default: auto)
  --firefox MODE       keep | deb (default: keep)
  --steam-dir DIR      Steam installation directory
  --install-to-steam   Copy the Proton runtime into compatibilitytools.d
  --reuse-prefix       Reuse an existing Wine prefix (default)
  --reinstall-prefix   Recreate the Wine prefix
  --with-spacenavd     Install and enable spacenavd
  --no-dimmer          Hide the black overlay Fusion draws behind its modal
                       dialogs. Needs the patched Wine runtime
                       (--runtime wine-fix); see README for the risks
  --dimmer             Show that overlay again (undoes a stored --no-dimmer)
  --set-default        Make this installation the desktop/MIME default

uninstall options:
  --dir DIR            Installation to remove
  --all                Remove all registered installations
  --purge              Remove the installation directory and logs
  --keep-prefix        Keep the Wine prefix
  --remove-packages    Remove packages installed by this installer
  --remove-system-changes
                       Revert system changes recorded in the manifest, remove
                       a provisioned Proton Python and the umu runtime

build options:
  --jobs N             Parallel build jobs (default: number of CPUs)
  --clean              Remove the previous build directory first
  --remove-build-image Remove the SteamRT image used by a successful build

Proton builds always run inside the SteamRT container and therefore require
Docker (rootful or rootless). Podman and other Docker wrappers are not
supported. There is no native Proton build path. The first build pulls the
SteamRT SDK image (~9.5 GB); use --remove-build-image to delete it again once
the build has completed successfully.

show-changes options:
  --dir DIR            Installation to describe (default: ~/.autodesk_fusion)
  --all                Describe every registered installation
  --with-journal       Add the recorded history and step attribution
  --disable-pager      Print directly instead of using a pager

clean options:
  --artifacts          Remove build artifacts
  --cache              Remove downloaded caches
  --logs               Remove logs and reports
  --all                Remove all of the above (default)
EOF
}

function cliUsageError {
    printf 'Error: %s\n\n' "$*" >&2
    cliUsage >&2
    exit "$afiExitUsage"
}

function cliTakeValue {
    local arg="$1"
    local next="${2-}"

    if [[ "$arg" == *=* ]]; then
        cliValue="${arg#*=}"
        cliConsumed=1
        return 0
    fi

    if [[ -z "$next" ]]; then
        return 1
    fi

    cliValue="$next"
    cliConsumed=2
    return 0
}

function cliParse {
    while (($# > 0)); do
        local arg="$1"

        case "$arg" in
            -h|--help|help)
                optHelp=1
                shift
                ;;
            --version)
                optVersion=1
                shift
                ;;
            install|uninstall|build|status|clean|doctor|show-changes)
                if [[ -n "$commandName" ]]; then
                    cliUsageError "Only one command may be specified."
                fi
                commandName="$arg"
                shift
                ;;
            --work-dir|--work-dir=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--work-dir requires a value."
                optWorkDir="$cliValue"
                shift "$cliConsumed"
                ;;
            --log-file|--log-file=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--log-file requires a value."
                optLogFile="$cliValue"
                shift "$cliConsumed"
                ;;
            --yes)
                optYes=1
                shift
                ;;
            --dry-run)
                optDryRun=1
                shift
                ;;
            --verbose|-v)
                optVerbose=1
                shift
                ;;
            --quiet|-q)
                optQuiet=1
                shift
                ;;
            --json)
                optJson=1
                shift
                ;;
            --with-journal)
                optWithJournal=1
                shift
                ;;
            --disable-pager)
                optDisablePager=1
                shift
                ;;
            --no-color)
                optNoColor=1
                shift
                ;;
            --set-default)
                optSetDefault=1
                shift
                ;;
            --offline)
                optOffline=1
                shift
                ;;
            --refresh)
                optRefresh=1
                shift
                ;;

            --runtime|--runtime=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--runtime requires a value."
                optRuntime="$cliValue"
                shift "$cliConsumed"
                ;;
            --proton-version|--proton-version=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--proton-version requires a value."
                optProtonVersion="$cliValue"
                shift "$cliConsumed"
                ;;
            --runtime-source|--runtime-source=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--runtime-source requires a value."
                optRuntimeSource="$cliValue"
                shift "$cliConsumed"
                ;;
            --runtime-dir|--runtime-dir=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--runtime-dir requires a value."
                optRuntimeDir="$cliValue"
                shift "$cliConsumed"
                ;;
            --idm-installer|--idm-installer=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--idm-installer requires a value."
                optIdmInstaller="$cliValue"
                shift "$cliConsumed"
                ;;
            --dir|--dir=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--dir requires a value."
                optInstallDir="$cliValue"
                shift "$cliConsumed"
                ;;
            --extensions|--extensions=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--extensions requires a value."
                optExtensions="$cliValue"
                shift "$cliConsumed"
                ;;
            --gpu|--gpu=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--gpu requires a value."
                optGpu="$cliValue"
                shift "$cliConsumed"
                ;;
            --firefox|--firefox=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--firefox requires a value."
                optFirefox="$cliValue"
                shift "$cliConsumed"
                ;;
            --steam-dir|--steam-dir=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--steam-dir requires a value."
                optSteamDir="$cliValue"
                shift "$cliConsumed"
                ;;
            --install-to-steam)
                optInstallToSteam=1
                shift
                ;;
            --reuse-prefix)
                optPrefixMode="reuse"
                shift
                ;;
            --reinstall-prefix)
                optPrefixMode="reinstall"
                shift
                ;;
            --with-spacenavd)
                optWithSpacenavd=1
                shift
                ;;
            --no-dimmer)
                optNoDimmer=1
                shift
                ;;
            --dimmer)
                optDimmer=1
                shift
                ;;
            --all)
                optAll=1
                shift
                ;;
            --purge)
                optPurge=1
                shift
                ;;
            --keep-prefix)
                optKeepPrefix=1
                shift
                ;;
            --remove-packages)
                optRemovePackages=1
                shift
                ;;
            --remove-system-changes)
                optRemoveSystemChanges=1
                shift
                ;;
            --jobs|--jobs=*)
                cliTakeValue "$arg" "${2-}" \
                    || cliUsageError "--jobs requires a value."
                optJobs="$cliValue"
                shift "$cliConsumed"
                ;;
            --clean)
                optBuildClean=1
                shift
                ;;
            --remove-build-image)
                optRemoveBuildImage=1
                shift
                ;;
            --artifacts|--cache|--logs)
                if [[ -n "$optCleanScope" ]]; then
                    cliUsageError "Only one clean scope may be specified."
                fi
                optCleanScope="${arg#--}"
                shift
                ;;
            --)
                cliUsageError "Unexpected argument: $arg"
                ;;
            wine|proton)
                if [[ "$commandName" == "build" && -z "$optBuildTarget" ]]; then
                    optBuildTarget="$arg"
                    shift
                else
                    cliUsageError "Unexpected argument: $arg"
                fi
                ;;
            *)
                cliUsageError "Unknown argument: $arg"
                ;;
        esac
    done
}

function cliValidate {
    if (( optHelp || optVersion )); then
        return 0
    fi

    if [[ -z "$commandName" ]]; then
        cliUsageError "No command specified. Use --help for usage."
    fi

    if (( optVerbose && optQuiet )); then
        cliUsageError "--verbose and --quiet cannot be combined."
    fi

    if (( optOffline && optRefresh )); then
        cliUsageError "--offline and --refresh cannot be combined."
    fi

    if (( optNoDimmer && optDimmer )); then
        cliUsageError "--no-dimmer and --dimmer cannot be combined."
    fi

    if (( optWithJournal )) && [[ "$commandName" != "show-changes" ]]; then
        cliUsageError "--with-journal is only valid with 'show-changes'."
    fi

    if (( optDisablePager )) && [[ "$commandName" != "show-changes" ]]; then
        cliUsageError "--disable-pager is only valid with 'show-changes'."
    fi

    case "$commandName" in
        install)
            optRuntime="${optRuntime:-wine}"
            case "$optRuntime" in
                wine|wine-fix|proton) ;;
                *) cliUsageError "Invalid --runtime value: $optRuntime" ;;
            esac

            if [[ "$optRuntime" == "proton" ]]; then
                optProtonVersion="${optProtonVersion:-$afiDefaultProtonVersion}"
                if [[ -z "$optProtonVersion" ]]; then
                    cliUsageError "--proton-version must not be empty."
                fi
            elif [[ -n "$optProtonVersion" ]]; then
                cliUsageError "--proton-version is only valid with --runtime proton."
            fi

            case "$optRuntimeSource" in
                auto|prebuilt|build) ;;
                *) cliUsageError "Invalid --runtime-source value: $optRuntimeSource" ;;
            esac

            case "$optGpu" in
                auto|nvidia|amd|intel) ;;
                *) cliUsageError "Invalid --gpu value: $optGpu" ;;
            esac

            case "$optFirefox" in
                keep|deb) ;;
                *) cliUsageError "Invalid --firefox value: $optFirefox" ;;
            esac

            if (( optInstallToSteam )) && [[ "$optRuntime" != "proton" ]]; then
                cliUsageError "--install-to-steam is only valid with --runtime proton."
            fi
            ;;
        uninstall)
            if (( optAll )) && [[ -n "$optInstallDir" ]]; then
                cliUsageError "--dir and --all cannot be combined."
            fi
            if (( optPurge && optKeepPrefix )); then
                cliUsageError "--purge and --keep-prefix cannot be combined."
            fi
            ;;
        build)
            if [[ "$optBuildTarget" != "wine" && "$optBuildTarget" != "proton" ]]; then
                cliUsageError "build requires a target: wine or proton."
            fi
            ;;
        status)
            ;;
        show-changes)
            if (( optAll )) && [[ -n "$optInstallDir" ]]; then
                cliUsageError "--dir and --all cannot be combined."
            fi
            ;;
        doctor)
            ;;
        clean)
            optCleanScope="${optCleanScope:-all}"
            if (( optAll )); then
                optCleanScope="all"
            fi
            ;;
        *)
            cliUsageError "Unknown command: $commandName"
            ;;
    esac

    if ((optRemoveBuildImage)); then
        case "$commandName" in
            build)
                if [[ "$optBuildTarget" != "proton" ]]; then
                    cliUsageError "--remove-build-image is only valid with 'build proton'."
                fi
                ;;
            install)
                if [[ "$optRuntime" != "proton" || "$optRuntimeSource" != "build" ]]; then
                    cliUsageError "--remove-build-image requires a Proton build (--runtime proton --runtime-source build)."
                fi
                ;;
            *)
                cliUsageError "--remove-build-image is only valid with 'build proton'."
                ;;
        esac
    fi

    if [[ -z "$optJobs" ]]; then
        optJobs="$(nproc 2>/dev/null || printf '1')"
    fi
    if [[ ! "$optJobs" =~ ^[1-9][0-9]*$ ]]; then
        cliUsageError "--jobs must be a positive integer."
    fi
}

function resolvePath {
    local path="$1"
    local tildePrefix
    tildePrefix='~'
    tildePrefix+='/'

    if [[ "$path" == "$tildePrefix"* ]]; then
        path="$HOME/${path#"$tildePrefix"}"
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

function cliResolvePaths {
    afiWorkDir="$(resolvePath "${optWorkDir:-$PWD}")"
    afiInstallDir="$(resolvePath "${optInstallDir:-$afiDefaultInstallDir}")"
    afiRuntimeDir="$(resolvePath "${optRuntimeDir:-$afiInstallDir/runtime}")"
    afiStateHome="$(resolvePath "${XDG_STATE_HOME:-$HOME/.local/state}/autodesk-fusion")"
    afiRegistryFile="$afiStateHome/registry"
    afiStateJournalDir="$afiStateHome/journal"
    afiStateLockFile="$afiStateHome/lock"
    afiStateLockDir="$afiStateHome/lock.d"

    afiReportDir="$afiWorkDir/reports"
    afiManifestDir="$afiWorkDir/manifests"
    afiInstallManifestDir="$afiInstallDir/.installer"
    afiLogDir="$afiWorkDir/logs"
    afiDownloadDir="$afiWorkDir/downloads"
    afiPatchDir="$afiWorkDir/patches"

    afiWineSourceDir="$afiWorkDir/$afiWineSourceName"
    afiWineBuildDir="$afiWorkDir/$afiWineBuildName"
    afiProtonSourceDir="$afiWorkDir/$afiProtonSourceName"
    afiProtonBuildDir="$afiWorkDir/$afiProtonBuildName"

    if [[ -n "$optLogFile" ]]; then
        afiLogFile="$(resolvePath "$optLogFile")"
    else
        afiLogFile=""
    fi

    if [[ -n "$optSteamDir" ]]; then
        afiSteamDir="$(resolvePath "$optSteamDir")"
    else
        afiSteamDir=""
    fi
}

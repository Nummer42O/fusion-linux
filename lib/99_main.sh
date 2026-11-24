# shellcheck shell=bash
# shellcheck disable=SC2034
#
# Main dispatch.
#

main() {
    cli_parse "$@"

    if ((OPT_HELP == 1)); then
        cli_usage
        return 0
    fi

    if ((OPT_VERSION == 1)); then
        printf '%s %s\n' "$AFI_NAME" "$AFI_VERSION"
        return 0
    fi

    cli_validate
    cli_resolve_paths

    if ((OPT_JSON == 1)); then
        OPT_QUIET=1
    fi

    ui_init
    summary_start "$COMMAND"

    platform_detect
    platform_print_banner

    if [[ "$COMMAND" != "status" ]]; then
        platform_validate_workdir
    fi

    case "$COMMAND" in
        install)
            install_run
            ;;
        uninstall)
            uninstall_run
            ;;
        build)
            build_run
            ;;
        status)
            status_run
            ;;
        clean)
            clean_run
            ;;
        *)
            cli_usage_error "Unknown command: $COMMAND"
            ;;
    esac
}

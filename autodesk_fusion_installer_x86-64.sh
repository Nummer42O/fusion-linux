#!/usr/bin/env bash
#
# Autodesk Fusion Installer for Linux
#
# Thin entrypoint: loads the modules from ./lib and dispatches to main.
#
set -Eeuo pipefail

: "${HOME:?HOME is not set}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$SCRIPT_DIR/lib"

MODULES=(
    00_meta.sh
    10_ui.sh
    20_cli.sh
    30_state.sh
    40_platform.sh
    50_deps.sh
    60_download.sh
    70_patch.sh
    80_build.sh
    90_install.sh
    95_uninstall.sh
    98_status.sh
    99_main.sh
)

for module in "${MODULES[@]}"; do
    if [[ ! -r "$MODULE_DIR/$module" ]]; then
        printf 'Error: missing installer module: %s\n' "$MODULE_DIR/$module" >&2
        exit 1
    fi
    # shellcheck source=/dev/null
    source "$MODULE_DIR/$module"
done

trap 'summary_on_exit $?' EXIT
main "$@"

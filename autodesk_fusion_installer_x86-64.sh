#!/usr/bin/env bash
#
# Autodesk Fusion Installer for Linux
#
# Thin entrypoint: loads the modules from ./lib and dispatches to main.
#
set -Eeuo pipefail

: "${HOME:?HOME is not set}"

scriptDir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
moduleDir="$scriptDir/lib"

modules=(
    00_meta.sh
    10_ui.sh
    20_cli.sh
    30_state.sh
    40_platform.sh
    50_deps.sh
    55_python.sh
    56_umu.sh
    60_download.sh
    70_patch.sh
    80_build.sh
    90_install.sh
    95_uninstall.sh
    97_changes.sh
    98_status.sh
    99_main.sh
)

for module in "${modules[@]}"; do
    if [[ ! -r "$moduleDir/$module" ]]; then
        printf 'Error: missing installer module: %s\n' "$moduleDir/$module" >&2
        exit 1
    fi
    # shellcheck source=/dev/null
    source "$moduleDir/$module"
done

trap 'summaryOnExit $?' EXIT
main "$@"

# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Runtime builds. Implemented in Phase 4.
#

function buildRun {
    if [[ "$optBuildTarget" == "wine" ]]; then
        notImplemented "Building the patched Wine runtime" "Phase 4"
    fi

    notImplemented "Building the patched Proton runtime" "Phase 4 (native placeholder until the spike is evaluated)"
}

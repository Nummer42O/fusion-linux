# shellcheck shell=bash
#
# Runtime builds. Implemented in Phase 4.
#

build_run() {
    if [[ "$OPT_BUILD_TARGET" == "wine" ]]; then
        not_implemented "Building the patched Wine runtime" "Phase 4"
    fi

    not_implemented "Building the patched Proton runtime" "Phase 4 (native placeholder until the spike is evaluated)"
}

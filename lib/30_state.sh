# shellcheck shell=bash
#
# State, registry and manifest support. Implemented in Phase 1.
#

state_init() {
    :
}

state_registry_path() {
    printf '%s\n' "$AFI_REGISTRY_FILE"
}

state_manifest_path() {
    printf '%s\n' "$AFI_INSTALL_MANIFEST_DIR/manifest"
}

state_add_note() {
    summary_add_note "$1"
}

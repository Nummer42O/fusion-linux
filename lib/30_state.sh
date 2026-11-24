# shellcheck shell=bash
# shellcheck disable=SC2154
#
# State, registry and manifest support. Implemented in Phase 1.
#

function stateInit {
    :
}

function stateRegistryPath {
    printf '%s\n' "$afiRegistryFile"
}

function stateManifestPath {
    printf '%s\n' "$afiInstallManifestDir/manifest"
}

function stateAddNote {
    summaryAddNote "$1"
}

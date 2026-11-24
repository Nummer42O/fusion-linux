# shellcheck shell=bash
# shellcheck disable=SC2034
#
# Installer metadata, defaults and exit codes. No side effects.
#

readonly AFI_NAME="Autodesk Fusion Installer for Linux"
readonly AFI_VERSION="3.0.0-dev"
readonly AFI_SCHEMA_VERSION=1

readonly AFI_EXIT_OK=0
readonly AFI_EXIT_ERROR=1
readonly AFI_EXIT_USAGE=2
readonly AFI_EXIT_UNSUPPORTED=3
readonly AFI_EXIT_NOT_IMPLEMENTED=70

readonly AFI_DEFAULT_INSTALL_DIR="$HOME/.autodesk_fusion"
readonly AFI_DEFAULT_PROTON_VERSION="GE-Proton11-Fusion"
readonly AFI_SUPPORTED_UBUNTU_VERSIONS=("22.04" "24.04")

# Work-root artifact names.
readonly AFI_WINE_SOURCE_NAME="fusion-wine-source"
readonly AFI_WINE_BUILD_NAME="fusion-wine-build"
readonly AFI_PROTON_SOURCE_NAME="fusion-proton-source"
readonly AFI_PROTON_BUILD_NAME="fusion-proton-build"

# Paths are resolved by cli_resolve_paths after argument parsing.
AFI_WORK_DIR=""
AFI_INSTALL_DIR=""
AFI_RUNTIME_DIR=""
AFI_STATE_HOME=""
AFI_REGISTRY_FILE=""
AFI_STEAM_DIR=""
AFI_REPORT_DIR=""
AFI_REPORT_FILE=""
AFI_MANIFEST_DIR=""
AFI_INSTALL_MANIFEST_DIR=""
AFI_LOG_DIR=""
AFI_LOG_FILE=""
AFI_DOWNLOAD_DIR=""
AFI_PATCH_DIR=""
AFI_WINE_SOURCE_DIR=""
AFI_WINE_BUILD_DIR=""
AFI_PROTON_SOURCE_DIR=""
AFI_PROTON_BUILD_DIR=""

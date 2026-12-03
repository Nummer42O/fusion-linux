# shellcheck shell=bash
# shellcheck disable=SC2154
# shellcheck disable=SC2034
#
# Installer metadata, defaults and exit codes. No side effects.
#

readonly afiName="Autodesk Fusion Installer for Linux"
readonly afiVersion="3.0.0-dev"
readonly afiSchemaVersion=1

readonly afiExitOk=0
readonly afiExitError=1
readonly afiExitUsage=2
readonly afiExitUnsupported=3
readonly afiExitNotImplemented=70

readonly afiDefaultInstallDir="$HOME/.autodesk_fusion"
readonly afiDefaultProtonVersion="GE-Proton11-Fusion"
readonly afiDefaultWineVersion="11.1"
readonly afiDefaultPythonVersion="3.12.16"
readonly afiProtonPythonMinVersion="3.12"
readonly afiDefaultUmuVersion="1.4.4"
readonly afiLauncherVersion=13
readonly afiWineToolsTimeoutSec=2400
readonly afiSupportedUbuntuVersions=("22.04" "24.04")

# Work-root artifact names.
readonly afiWineSourceName="fusion-wine-source"
readonly afiWineBuildName="fusion-wine-build"
readonly afiProtonSourceName="fusion-proton-source"
readonly afiProtonBuildName="fusion-proton-build"

# Paths are resolved by cliResolvePaths after argument parsing.
afiInstallerDir="${scriptDir:-$PWD}"
afiWorkDir=""
afiInstallDir=""
afiRuntimeDir=""
afiStateHome=""
afiRegistryFile=""
afiSteamDir=""
afiStateJournalDir=""
afiStateLockFile=""
afiStateLockDir=""
afiRunId=""
afiCurrentJournal=""
afiStateInitialized=0
afiInstallId=""
afiInstallManifestFile=""
afiWorkManifestFile=""
afiManifestInitialized=0
afiUndoCounter=0
afiReportDir=""
afiReportFile=""
afiManifestDir=""
afiInstallManifestDir=""
afiLogDir=""
afiLogFile=""
afiDownloadDir=""
afiPatchDir=""
afiWineSourceDir=""
afiWineBuildDir=""
afiProtonSourceDir=""
afiProtonBuildDir=""

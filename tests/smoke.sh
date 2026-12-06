#!/usr/bin/env bash
#
# Minimal local smoke test. No network access, package installation or root
# privileges are required.
#
set -Eeuo pipefail

baseDir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
installer="$baseDir/autodesk_fusion_installer_x86-64.sh"
tmpDir="$(mktemp -d)"
trap 'rm -rf "$tmpDir"' EXIT

export HOME="$tmpDir/home"
export XDG_STATE_HOME="$tmpDir/state"
export XDG_DATA_HOME="$tmpDir/data"
mkdir -p "$XDG_DATA_HOME"
workDir="$tmpDir/work"
installDir="$tmpDir/install"
appsDir="$HOME/.local/share/applications"
mkdir -p "$HOME" "$workDir" "$XDG_STATE_HOME/autodesk-fusion"
cd "$workDir"

passCount=0

pass() {
    passCount=$((passCount + 1))
    printf 'ok %d - %s\n' "$passCount" "$1"
}

fail() {
    printf 'not ok - %s\n' "$1" >&2
    exit 1
}

assertContains() {
    local value="$1"
    local expected="$2"
    local label="$3"
    [[ "$value" == *"$expected"* ]] || fail "$label"
}

assertMissing() {
    local path="$1"
    local label="$2"
    [[ ! -e "$path" ]] || fail "$label"
}

assertPresent() {
    local path="$1"
    local label="$2"
    [[ -e "$path" ]] || fail "$label"
}

helpOutput="$("$installer" --help 2>&1)"
assertContains "$helpOutput" "Usage:" "help output"
pass "help"

versionOutput="$("$installer" --version 2>&1)"
assertContains "$versionOutput" "Autodesk Fusion Installer" "version output"
pass "version"

statusOutput="$("$installer" status --json 2>&1)"
assertContains "$statusOutput" '"command":"status"' "status JSON"
assertContains "$statusOutput" '"pythonVersion"' "status JSON Python field"
assertContains "$statusOutput" '"umuVersion"' "status JSON umu field"
pass "status JSON"

installOutput="$("$installer" install --dry-run --yes --dir "$installDir" 2>&1)"
assertContains "$installOutput" "Result: dry-run" "install dry-run result"
assertMissing "$installDir" "install dry-run must not create the install directory"
[[ "$installOutput" != *"Proton Python"* ]] \
    || fail "wine dry-run must not prepare the Proton Python"
pass "install dry-run"

protonOutput="$("$installer" build proton --dry-run --yes 2>&1)"
assertContains "$protonOutput" "SteamRT" "container Proton dry-run"
pass "container proton dry-run"

buildModeStatus=0
buildModeOutput="$("$installer" build proton --build-mode=container --dry-run --yes 2>&1)" \
    || buildModeStatus=$?
[[ "$buildModeStatus" -eq 2 ]] \
    || fail "--build-mode must be rejected with exit code 2 (got $buildModeStatus)"
assertContains "$buildModeOutput" "Unknown argument: --build-mode=container" \
    "unknown option message"
pass "unknown option rejected"

removeImageStatus=0
removeImageOutput="$("$installer" build wine --remove-build-image --dry-run --yes 2>&1)" \
    || removeImageStatus=$?
[[ "$removeImageStatus" -eq 2 ]] \
    || fail "--remove-build-image with wine must exit 2 (got $removeImageStatus)"
assertContains "$removeImageOutput" "--remove-build-image is only valid with 'build proton'" \
    "--remove-build-image validation message"
pass "--remove-build-image validation"

removeImageDryOutput="$("$installer" build proton --remove-build-image --dry-run --yes 2>&1)" \
    || fail "--remove-build-image dry-run must succeed"
assertContains "$removeImageDryOutput" "SteamRT" "remove-build-image dry-run"
pass "--remove-build-image dry-run"

installRemoveImageStatus=0
"$installer" install --remove-build-image --dry-run --yes --dir "$installDir" \
    >/dev/null 2>&1 || installRemoveImageStatus=$?
[[ "$installRemoveImageStatus" -eq 2 ]] \
    || fail "install --remove-build-image must exit 2 (got $installRemoveImageStatus)"
pass "--remove-build-image rejected for install"

installBuildImageOutput="$("$installer" install --runtime proton --runtime-source build \
    --remove-build-image --dry-run --yes --dir "$installDir" 2>&1)" \
    || fail "install --runtime proton --runtime-source build --remove-build-image dry-run must succeed"
assertContains "$installBuildImageOutput" "would prepare Proton" "install-driven Proton build dry-run"
pass "--remove-build-image accepted for install-driven builds"

protonPythonOutput="$("$installer" install --runtime proton --dry-run --yes \
    --dir "$installDir" 2>&1)"
assertContains "$protonPythonOutput" "would prepare the Proton Python interpreter" \
    "proton install dry-run Python preparation"
assertContains "$protonPythonOutput" "would install umu-launcher" \
    "proton install dry-run umu preparation"
assertContains "$protonPythonOutput" "would write the Proton runner" \
    "proton install dry-run umu wrapper"
assertContains "$protonPythonOutput" "Steam Runtime container" \
    "proton install dry-run container runtime"
assertContains "$protonPythonOutput" "would install the Autodesk Identity Manager" \
    "proton install dry-run Identity Manager"
pass "proton install Python/umu dry-run"

pythonVersion="3.12.16"
pyenvRoot="$tmpDir/pyenv"
pythonInstall="$tmpDir/python-install"
mkdir -p "$pyenvRoot/versions/$pythonVersion/bin"
printf '#!/usr/bin/env bash\nexit 0\n' \
    >"$pyenvRoot/versions/$pythonVersion/bin/python3"
chmod 0755 "$pyenvRoot/versions/$pythonVersion/bin/python3"

writePythonFixture() {
    local installDirPath="$1"
    local id="$2"

    mkdir -p "$installDirPath/.installer"
    cat >"$installDirPath/.installer/manifest" <<EOF
schema=1
id=$id
state=installed
installDir=$installDirPath
workDir=$workDir
runtime=proton
protonVersion=GE-Proton11-Fusion
prefix=$installDirPath/protonprefix/pfx
pythonVersion=$pythonVersion
pythonInterpreter=$pyenvRoot/versions/$pythonVersion/bin/python3
pythonManaged=pyenv
undo.1=removePyenvVersion|$pythonVersion|$pyenvRoot
EOF
}

writePythonFixture "$pythonInstall" "python-keep"
"$installer" uninstall --dir "$pythonInstall" --yes >/tmp/afi-smoke-python-keep.out 2>&1 \
    || fail "uninstall without --remove-system-changes must succeed"
assertPresent "$pyenvRoot/versions/$pythonVersion" \
    "uninstall must keep a pyenv Python without --remove-system-changes"
pass "uninstall keeps Proton Python by default"

writePythonFixture "$pythonInstall" "python-remove"
"$installer" uninstall --dir "$pythonInstall" --remove-system-changes --yes \
    >/tmp/afi-smoke-python-remove.out 2>&1 \
    || fail "uninstall with --remove-system-changes must succeed"
assertMissing "$pyenvRoot/versions/$pythonVersion" \
    "uninstall --remove-system-changes must remove the provisioned pyenv Python"
pass "uninstall removes provisioned Proton Python"

mkdir -p "$pyenvRoot/versions/$pythonVersion/bin"
printf '#!/usr/bin/env bash\nexit 0\n' \
    >"$pyenvRoot/versions/$pythonVersion/bin/python3"
chmod 0755 "$pyenvRoot/versions/$pythonVersion/bin/python3"

sharedA="$tmpDir/shared-a"
sharedB="$tmpDir/shared-b"
writePythonFixture "$sharedA" "shared-a"
writePythonFixture "$sharedB" "shared-b"
printf 'shared-a\tinstalled\tproton\t%s\t2026-01-01T00:00:00+00:00\nshared-b\tinstalled\tproton\t%s\t2026-01-01T00:00:00+00:00\n' \
    "$sharedA" "$sharedB" >"$XDG_STATE_HOME/autodesk-fusion/registry"

"$installer" uninstall --dir "$sharedA" --remove-system-changes --yes \
    >/tmp/afi-smoke-python-shared-a.out 2>&1 \
    || fail "uninstalling the first shared installation must succeed"
assertPresent "$pyenvRoot/versions/$pythonVersion" \
    "a pyenv Python used by another installation must be kept"
pass "shared Proton Python is kept"

"$installer" uninstall --dir "$sharedB" --remove-system-changes --yes \
    >/tmp/afi-smoke-python-shared-b.out 2>&1 \
    || fail "uninstalling the last shared installation must succeed"
assertMissing "$pyenvRoot/versions/$pythonVersion" \
    "the last installation must remove the shared pyenv Python"
pass "shared Proton Python is removed with the last installation"

umuRuntime="$XDG_DATA_HOME/umu"
umuInstall="$tmpDir/umu-install"

writeUmuFixture() {
    local installDirPath="$1"
    local id="$2"

    mkdir -p "$installDirPath/.installer" "$umuRuntime/steamrt4/fake"
    cat >"$installDirPath/.installer/manifest" <<EOF
schema=1
id=$id
state=installed
installDir=$installDirPath
workDir=$workDir
runtime=proton
protonVersion=GE-Proton11-Fusion
prefix=$installDirPath/protonprefix/pfx
pythonVersion=$pythonVersion
umuVersion=1.4.4
umuRuntimePath=$umuRuntime
undo.1=removeUmuRuntime|$umuRuntime
EOF
}

writeUmuFixture "$umuInstall" "umu-keep"
"$installer" uninstall --dir "$umuInstall" --yes >/tmp/afi-smoke-umu-keep.out 2>&1 \
    || fail "uninstall without --remove-system-changes must succeed"
assertPresent "$umuRuntime" \
    "uninstall must keep the umu runtime without --remove-system-changes"
pass "uninstall keeps the umu runtime by default"

writeUmuFixture "$umuInstall" "umu-remove"
"$installer" uninstall --dir "$umuInstall" --remove-system-changes --yes \
    >/tmp/afi-smoke-umu-remove.out 2>&1 \
    || fail "uninstall with --remove-system-changes must succeed"
assertMissing "$umuRuntime" \
    "uninstall --remove-system-changes must remove the umu runtime"
pass "uninstall removes the umu runtime"

containerVariant="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/56_umu.sh"
    umuRuntimeVariantForAppid 4183110
)"
[[ "$containerVariant" == "steamrt4" ]] \
    || fail "appid 4183110 must map to steamrt4 (got '$containerVariant')"

unknownVariant=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/56_umu.sh"
    umuRuntimeVariantForAppid 999999
) >/dev/null 2>&1 || unknownVariant=$?
[[ "$unknownVariant" -ne 0 ]] || fail "an unknown appid must not map to a runtime"
pass "Steam Runtime appid mapping"

protonManifestDir="$tmpDir/proton-manifest"
mkdir -p "$protonManifestDir"
cat >"$protonManifestDir/toolmanifest.vdf" <<'EOF'
"manifest"
{
  "version" "2"
  "commandline" "/proton %verb%"
  "require_tool_appid" "4183110"
  "use_sessions" "1"
  "compatmanager_layer_name" "proton"
}
EOF

detectedAppid="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/56_umu.sh"
    umuRequiredToolAppid "$protonManifestDir"
)"
[[ "$detectedAppid" == "4183110" ]] \
    || fail "require_tool_appid must be read from toolmanifest.vdf (got '$detectedAppid')"

cat >"$protonManifestDir/toolmanifest.vdf" <<'EOF'
"manifest"
{
  "version" "2"
  "commandline" "/proton %verb%"
}
EOF

missingAppid=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/56_umu.sh"
    umuRequiredToolAppid "$protonManifestDir"
) >/dev/null 2>&1 || missingAppid=$?
[[ "$missingAppid" -ne 0 ]] \
    || fail "a Proton manifest without require_tool_appid must be rejected"
pass "Proton container manifest validation"

doctorInstall="$tmpDir/doctor-install"
doctorRuntimeDir="$doctorInstall/runtime/GE-Proton11-Fusion"
mkdir -p "$doctorInstall/.installer" "$doctorRuntimeDir" "$doctorInstall/protonprefix" \
    "$umuRuntime/steamrt4" "$pyenvRoot/versions/$pythonVersion/bin"
printf '#!/usr/bin/env bash\nexit 0\n' \
    >"$pyenvRoot/versions/$pythonVersion/bin/python3"
chmod 0755 "$pyenvRoot/versions/$pythonVersion/bin/python3"
touch "$umuRuntime/steamrt4/mtree.txt.gz"
cat >"$doctorRuntimeDir/toolmanifest.vdf" <<'EOF'
"manifest"
{
  "version" "2"
  "commandline" "/proton %verb%"
  "require_tool_appid" "4183110"
  "use_sessions" "1"
  "compatmanager_layer_name" "proton"
}
EOF
cat >"$doctorInstall/.installer/manifest" <<EOF
schema=1
id=doctor-fixture
state=installed
installDir=$doctorInstall
workDir=$workDir
runtime=proton
protonVersion=GE-Proton11-Fusion
prefix=$doctorInstall/protonprefix/pfx
pythonVersion=$pythonVersion
pythonInterpreter=$pyenvRoot/versions/$pythonVersion/bin/python3
pythonManaged=pyenv
umuVersion=1.4.4
umuRuntimePath=$umuRuntime
umuRuntimeAppid=4183110
umuRuntimeVariant=steamrt4
EOF

doctorOutput="$("$installer" doctor --dir "$doctorInstall" 2>&1 || true)"
assertContains "$doctorOutput" "Proton container runtime: steamrt4" \
    "doctor must report the container runtime"
assertContains "$doctorOutput" "Steam Runtime installed" \
    "doctor must report an installed Steam Runtime"
pass "doctor reports the Proton container runtime"

mkdir -p "$doctorInstall/protonprefix/pfx"
printf '[Software\\\\Wine\\\\DllOverrides] 1234\n"bcp47langs"=""\n' \
    >"$doctorInstall/protonprefix/pfx/user.reg"
legacyDoctorOutput="$("$installer" doctor --dir "$doctorInstall" 2>&1 || true)"
assertContains "$legacyDoctorOutput" "Legacy bcp47langs DLL override present" \
    "doctor must flag the legacy bcp47langs override"
rm -f "$doctorInstall/protonprefix/pfx/user.reg"
cleanDoctorOutput="$("$installer" doctor --dir "$doctorInstall" 2>&1 || true)"
assertContains "$cleanDoctorOutput" "No legacy bcp47langs override" \
    "doctor must accept a prefix without the legacy override"
pass "doctor reports the legacy bcp47langs override"

idmDoctorOutput="$("$installer" doctor --dir "$doctorInstall" 2>&1 || true)"
assertContains "$idmDoctorOutput" "Vendor Identity Manager missing" \
    "doctor must flag the missing vendor Identity Manager"
mkdir -p "$doctorInstall/protonprefix/pfx/drive_c/Program Files/Autodesk/AdskIdentityManager/1.21.2.2"
printf '{}\n' \
    >"$doctorInstall/protonprefix/pfx/drive_c/Program Files/Autodesk/AdskIdentityManager/1.21.2.2/AdskIdentityManager.config"
idmDoctorOutput="$("$installer" doctor --dir "$doctorInstall" 2>&1 || true)"
assertContains "$idmDoctorOutput" "Vendor Identity Manager installed" \
    "doctor must accept an installed vendor Identity Manager"
pass "doctor reports the vendor Identity Manager"

doctorOptionsDir="$doctorInstall/protonprefix/pfx/drive_c/users/steamuser/AppData/Local/Autodesk/Neutron Platform/Options"
mkdir -p "$doctorOptionsDir"
printf '<option driverOptionId="d" Value="VirtualDeviceGLCore" />' \
    | iconv -f UTF-8 -t UTF-16 >"$doctorOptionsDir/NMachineSpecificOptions.xml"
driverDoctorOutput="$("$installer" doctor --dir "$doctorInstall" 2>&1 || true)"
assertContains "$driverDoctorOutput" "Fusion graphics driver: VirtualDeviceGLCore" \
    "doctor must read the Fusion graphics driver from the deep options path"
pass "doctor reports the Fusion graphics driver"

downloadDirFixture="$tmpDir/downloads"
mkdir -p "$downloadDirFixture"
for name in winetricks FusionClientInstaller.exe \
    MicrosoftEdgeWebView2RuntimeInstallerX64.exe siappdll.dll autodesk_fusion.svg; do
    printf 'payload' >"$downloadDirFixture/$name"
    printf 'size=7\n' >"$downloadDirFixture/$name.meta"
done

completeOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/60_download.sh"
    afiDownloadDir="$downloadDirFixture"
    optOffline=1
    optDryRun=0
    downloadCheck && printf 'complete'
)"
[[ "$completeOutput" == "complete" ]] \
    || fail "an intact download cache must satisfy downloadCheck"

rm -f "$downloadDirFixture/FusionClientInstaller.exe"
missingOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/60_download.sh"
    afiDownloadDir="$downloadDirFixture"
    optOffline=1
    optDryRun=0
    downloadMissingFiles
)"
assertContains "$missingOutput" "FusionClientInstaller.exe" \
    "a missing download must be reported"

truncatedOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/60_download.sh"
    afiDownloadDir="$downloadDirFixture"
    optOffline=1
    optDryRun=0
    printf 'payload' >"$afiDownloadDir/winetricks"
    printf 'size=999999\n' >"$afiDownloadDir/winetricks.meta"
    downloadMissingFiles
)"
assertContains "$truncatedOutput" "winetricks" \
    "a truncated download must be reported"

verifyStatus=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/60_download.sh"
    afiDownloadDir="$downloadDirFixture"
    optOffline=1
    optDryRun=0
    downloadVerify
) >/dev/null 2>&1 || verifyStatus=$?
[[ "$verifyStatus" -ne 0 ]] \
    || fail "downloadVerify must fail when required downloads are incomplete"
pass "download cache validation"

linkTarget="$tmpDir/link-target"
linkPrefix="$tmpDir/link-prefix"
linkUserDir="$linkPrefix/drive_c/users/steamuser"
mkdir -p "$linkTarget/DXVK" "$linkUserDir/Downloads"
printf 'payload' >"$linkTarget/FusionClientInstaller.exe"
printf 'reg\n' >"$linkTarget/DXVK/DXVK.reg"

linkResult="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    ensureDir() { mkdir -p "$1"; }
    logWarn() { :; }
    stateRecordSystem() { :; }
    die() { printf 'die: %s\n' "$1" >&2; exit 1; }
    afiDownloadDir="$linkTarget"
    wineDownloadsDir="$linkUserDir/Downloads"
    optDryRun=0
    installEnsureDownloadsLink
    installEnsureDownloadsLink
    printf 'target=%s\n' "$(readlink -- "$wineDownloadsDir")"
    [[ -f "$wineDownloadsDir/FusionClientInstaller.exe" ]] \
        && printf 'installer=visible\n'
    [[ -f "$wineDownloadsDir/DXVK/DXVK.reg" ]] && printf 'dxvk=visible\n'
)"
assertContains "$linkResult" "target=$linkTarget" \
    "the Downloads entry must link to the download cache"
assertContains "$linkResult" "installer=visible" \
    "the client installer must be visible through the Downloads link"
assertContains "$linkResult" "dxvk=visible" \
    "nested download files must be visible through the Downloads link"

# winetricks sandbox replaces the link with a real directory
rm -f "$linkUserDir/Downloads"
mkdir -p "$linkUserDir/Downloads"
printf 'leftover\n' >"$linkUserDir/Downloads/leftover.txt"
backupResult="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    ensureDir() { mkdir -p "$1"; }
    logWarn() { :; }
    stateRecordSystem() { :; }
    die() { printf 'die: %s\n' "$1" >&2; exit 1; }
    afiDownloadDir="$linkTarget"
    wineDownloadsDir="$linkUserDir/Downloads"
    optDryRun=0
    installEnsureDownloadsLink
    printf 'target=%s\n' "$(readlink -- "$wineDownloadsDir")"
    [[ -f "$wineDownloadsDir/FusionClientInstaller.exe" ]] \
        && printf 'installer=visible\n'
)"
assertContains "$backupResult" "target=$linkTarget" \
    "a real Downloads directory must be replaced by the cache link"
assertContains "$backupResult" "installer=visible" \
    "the cache link must expose the client installer after replacement"
if ! compgen -G "$linkUserDir/Downloads.afi-backup-*" >/dev/null; then
    fail "a non-empty Downloads directory must be moved aside, not deleted"
fi
pass "Downloads link survives the winetricks sandbox"

overrideFile="$tmpDir/overrides.reg"
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    die() { printf 'die: %s\n' "$1" >&2; exit 1; }
    installWriteProtonOverrides "$overrideFile"
)
assertPresent "$overrideFile" "the Proton override file must be written"
assertContains "$(cat "$overrideFile")" "adpclientservice.exe" \
    "the Proton override file must keep the client overrides"
if grep -qi 'bcp47langs' "$overrideFile"; then
    fail "the Proton override file must not disable bcp47langs (Fusion crashes with exit code 5)"
fi
pass "Proton overrides do not disable bcp47langs"

legacyPrefix="$tmpDir/legacy-prefix"
mkdir -p "$legacyPrefix"
printf '[Software\\\\Wine\\\\DllOverrides] 1234\n"bcp47langs"=""\n' \
    >"$legacyPrefix/user.reg"
legacyFound=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    installLegacyBcp47Present "$legacyPrefix"
) && legacyFound=1
[[ "$legacyFound" -eq 1 ]] || fail "a legacy bcp47langs override must be detected"

printf '[Software\\\\Wine\\\\DllOverrides] 1234\n"msvcp140"="native"\n' \
    >"$legacyPrefix/user.reg"
legacyFound=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    installLegacyBcp47Present "$legacyPrefix"
) && legacyFound=1
[[ "$legacyFound" -eq 0 ]] || fail "a clean user.reg must not report a legacy override"
pass "legacy bcp47langs override detection"

diagInstall="$tmpDir/diag-install"
mkdir -p "$diagInstall/bin" "$diagInstall/logs"
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/20_cli.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallDir="$diagInstall"
    afiInstallManifestFile=""
    afiCurrentJournal=""
    optDryRun=0
    uiInit
    installWriteDiagnostics
)
assertPresent "$diagInstall/bin/autodesk_fusion_diagnostics.sh" \
    "the diagnostics helper must be installed"
diagOutput="$(WINEPREFIX="$tmpDir/diag-prefix" \
    "$diagInstall/bin/autodesk_fusion_diagnostics.sh" 5 "/prefix/Fusion360.exe" 2>&1)"
assertContains "$diagOutput" "Fusion exited with code 5" \
    "the diagnostics helper must report the exit code"
assertContains "$diagOutput" "STATUS_ACCESS_VIOLATION" \
    "the diagnostics helper must explain exit code 5"
assertPresent "$diagInstall/logs/last-launch.log" \
    "the diagnostics helper must write last-launch.log"
assertContains "$(cat "$diagInstall/logs/last-launch.log")" "exit=5" \
    "last-launch.log must record the exit code"
pass "launcher diagnostics bundle"

staleHome="$tmpDir/stale-home"
mkdir -p "$staleHome"
printf 'old proton log\nUnhandled exception: page fault\n' >"$staleHome/steam-0.log"
touch -d '2 hours ago' "$staleHome/steam-0.log"
staleOutput="$(HOME="$staleHome" WINEPREFIX="$tmpDir/stale-prefix" \
    "$diagInstall/bin/autodesk_fusion_diagnostics.sh" 5 "/prefix/Fusion360.exe" \
    "$(date -Iseconds)" 2>&1)"
assertContains "$staleOutput" "Fusion exited with code 5" \
    "the diagnostics helper must still report the exit code"
assertContains "$(cat "$diagInstall/logs/last-launch.log")" \
    "no Proton log written after this launch started" \
    "the diagnostics bundle must not attribute stale Proton logs to a launch"
assertContains "$(cat "$diagInstall/logs/last-launch.log")" \
    "no Identity Services activity after this launch started" \
    "the diagnostics bundle must report missing identity activity"
pass "diagnostics ignore logs from earlier runs"

idmPrefix="$tmpDir/idm-prefix"
mkdir -p "$idmPrefix/drive_c"
WINEPREFIX="$idmPrefix" "$diagInstall/bin/autodesk_fusion_diagnostics.sh" 5 \
    "/prefix/Fusion360.exe" >/dev/null 2>&1
assertContains "$(cat "$diagInstall/logs/last-launch.log")" \
    "vendor Identity Manager not installed" \
    "the diagnostics bundle must report the missing vendor Identity Manager"
mkdir -p "$idmPrefix/drive_c/Program Files/Autodesk/AdskIdentityManager/1.21.2.2"
printf '{}\n' \
    >"$idmPrefix/drive_c/Program Files/Autodesk/AdskIdentityManager/1.21.2.2/AdskIdentityManager.config"
WINEPREFIX="$idmPrefix" "$diagInstall/bin/autodesk_fusion_diagnostics.sh" 5 \
    "/prefix/Fusion360.exe" >/dev/null 2>&1
if grep -qF "vendor Identity Manager not installed" "$diagInstall/logs/last-launch.log"; then
    fail "the diagnostics bundle must not report the Identity Manager missing when it is installed"
fi
pass "diagnostics report the missing vendor Identity Manager"

idmCheckPrefix="$tmpDir/idm-check-prefix"
mkdir -p "$idmCheckPrefix/drive_c"
idmCheckOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$idmCheckPrefix"
    installIdmCheck && printf 'installed' || true
)"
[[ -z "$idmCheckOutput" ]] || fail "installIdmCheck must reject a prefix without the vendor Identity Manager"
mkdir -p "$idmCheckPrefix/drive_c/Program Files/Autodesk/AdskIdentityManager/1.21.2.2"
printf '{}
' >"$idmCheckPrefix/drive_c/Program Files/Autodesk/AdskIdentityManager/1.21.2.2/AdskIdentityManager.config"
idmCheckOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$idmCheckPrefix"
    installIdmCheck && printf 'installed' || true
)"
[[ "$idmCheckOutput" == "installed" ]] || fail "installIdmCheck must accept an installed vendor Identity Manager"
idmUrl="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/60_download.sh"
    printf "%s" "$afiIdentityManagerUrl"
)"
assertContains "$idmUrl" "dds.autodesk.com/NetSWDLD/ODIS/prd/1.0/IDSDK/" \
    "the Identity Manager must come from the public Autodesk CDN"
pass "vendor Identity Manager step"

glibcLow="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    installGlibcAtLeast 2.1 && printf yes || true
)"
[[ "$glibcLow" == "yes" ]] || fail "installGlibcAtLeast must accept an older requirement"
glibcHigh="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    installGlibcAtLeast 9.99 && printf yes || true
)"
[[ -z "$glibcHigh" ]] || fail "installGlibcAtLeast must reject a newer requirement"
wineUrl="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    printf "%s %s" "$afiPrebuiltWineUrl" "$afiPrebuiltWineSha256"
)"
assertContains "$wineUrl" "releases/download/Version_3/fusion-wine-build.tar.gz"     "the prebuilt Wine must be pinned to the release without the update wrapper"
assertContains "$wineUrl" "9fdce4df30d59bae6ba74568acb9299b0d56ca901a65925c3b5ed6cde26d9394"     "the prebuilt Wine must be checksum pinned"
pass "prebuilt Wine pin and glibc guard"

lockHome="$tmpDir/lock-home"
mkdir -p "$lockHome"
staleLockOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    afiStateHome="$lockHome"
    afiStateLockDir="$lockHome/lock.d"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    mkdir -p "$afiStateLockDir"
    echo 999999 >"$afiStateLockDir/pid"
    uiInit >/dev/null 2>&1
    stateLock && printf 'acquired'
)"
[[ "$staleLockOut" == "acquired" ]] \
    || fail "stateLock must remove a lock whose owner is gone"
liveLockOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    afiStateHome="$lockHome"
    afiStateLockDir="$lockHome/lock.d"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    mkdir -p "$afiStateLockDir"
    echo $$ >"$afiStateLockDir/pid"
    uiInit >/dev/null 2>&1
    stateLock && printf 'acquired'
)" || true
[[ "$liveLockOut" != *acquired* ]] \
    || fail "stateLock must refuse a lock whose owner is alive"
pass "state lock survives stale holders"

assertContains "$(cat "$baseDir/lib/90_install.sh")" \
    'Name=Autodesk Fusion Identity Manager (${optRuntime:-wine}, $afiInstallId)' \
    "the adskidmgr handler must carry a distinguishing name per installation"
assertContains "$(cat "$baseDir/lib/90_install.sh")" \
    'Name=Autodesk Fusion (${optRuntime:-wine}, $afiInstallId)' \
    "the Fusion desktop entry must carry a distinguishing name per installation"
pass "adskidmgr handler naming"

dxvkPrefix="$tmpDir/dxvk-prefix"
mkdir -p "$dxvkPrefix"
dxvkWineOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$dxvkPrefix"
    protonUmu=0
    installDxvkCheck && printf 'installed' || true
)"
[[ -z "$dxvkWineOut" ]] \
    || fail "installDxvkCheck must report a prefix without DXVK"
touch "$dxvkPrefix/.afi-dxvk-installed"
dxvkWineOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$dxvkPrefix"
    protonUmu=0
    installDxvkCheck && printf 'installed' || true
)"
[[ "$dxvkWineOut" == "installed" ]] \
    || fail "installDxvkCheck must accept an installed DXVK"
dxvkProtonOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$tmpDir/nonexistent-prefix"
    protonUmu=1
    installDxvkCheck && printf 'installed' || true
)"
[[ "$dxvkProtonOut" == "installed" ]] \
    || fail "installDxvkCheck must skip DXVK on Proton, which ships it"
pass "DXVK step for the QtWebEngine panels"

# Wine's winemenubuilder creates a second, confusingly named launcher for
# x-scheme-handler/fusion360 ("NLauncher Application") plus Autodesk file types.
# It must be disabled and its leftovers removed.
assertContains "$(cat "$baseDir/lib/90_install.sh")" 'winemenubuilder.exe' \
    "the prefix must disable Wine's desktop integration"
wineAppsDir="$HOME/.local/share/applications"
mkdir -p "$wineAppsDir/wine/Programs/Autodesk" "$HOME/.local/share/desktop-directories"
printf 'x\n' >"$wineAppsDir/wine-protocol-fusion360.desktop"
printf 'x\n' >"$wineAppsDir/wine-extension-f3d.desktop"
printf 'x\n' >"$wineAppsDir/wine-extension-pdf.desktop"
printf 'x\n' >"$wineAppsDir/wine/Programs/Autodesk/Autodesk Fusion.desktop"
printf 'x\n' >"$HOME/.local/share/desktop-directories/wine-Programs-Autodesk.directory"
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    afiCurrentJournal="" afiInstallManifestFile=""
    uiInit >/dev/null 2>&1
    installRemoveWineMenuIntegration
) >/dev/null 2>&1
[[ -e "$wineAppsDir/wine-protocol-fusion360.desktop" ]] \
    && fail "the NLauncher protocol entry must be removed"
[[ -e "$wineAppsDir/wine-extension-f3d.desktop" ]] \
    && fail "the Autodesk file-type handlers must be removed"
[[ -e "$wineAppsDir/wine/Programs/Autodesk" ]] \
    && fail "the Wine Autodesk menu entry must be removed"
[[ -e "$HOME/.local/share/desktop-directories/wine-Programs-Autodesk.directory" ]] \
    && fail "the Wine Autodesk menu directory must be removed"
assertPresent "$wineAppsDir/wine-extension-pdf.desktop" \
    "handlers of other file types must be left alone"
pass "Wine's duplicate Fusion launcher is disabled and removed"

overrideManifest="$tmpDir/overrides.manifest"
printf 'system.overrides=applied\n' >"$overrideManifest"
overrideCheckOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallManifestFile="$overrideManifest"
    winePfx="$tmpDir/overrides-prefix"
    mkdir -p "$winePfx"
    installOverridesCheck && printf 'current' || true
)"
[[ -z "$overrideCheckOut" ]] \
    || fail "an installation without the menu-integration marker must re-run the overrides step"
printf 'system.menu-integration=winemenubuilder disabled\n' >>"$overrideManifest"
overrideCheckOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallManifestFile="$overrideManifest"
    winePfx="$tmpDir/overrides-prefix"
    installOverridesCheck && printf 'current' || true
)"
[[ "$overrideCheckOut" == "current" ]] \
    || fail "the overrides step must not re-run once the menu-integration marker is set"
pass "overrides step re-runs once to retire the Wine menu integration"

gpuHybrid="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    printf '%s\n' "00:02.0 VGA compatible controller: Intel Corporation Alder Lake-P" \
        "01:00.0 3D controller: NVIDIA Corporation GA107M" \
        | installGpuVendorFromList
)"
[[ "$gpuHybrid" == "NVIDIA" ]] \
    || fail "GPU detection must prefer a dedicated NVIDIA GPU over an Intel iGPU"
gpuAmd="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    printf '%s\n' "00:02.0 VGA compatible controller: Intel Corporation" \
        "03:00.0 VGA compatible controller: Advanced Micro Devices [AMD/ATI] Navi" \
        | installGpuVendorFromList
)"
[[ "$gpuAmd" == "AMD" ]] \
    || fail "GPU detection must prefer AMD over Intel"
gpuIntel="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    printf '%s\n' "00:02.0 VGA compatible controller: Intel Corporation" \
        | installGpuVendorFromList
)"
[[ "$gpuIntel" == "Intel" ]] \
    || fail "GPU detection must fall back to Intel"
pass "GPU detection prefers a dedicated GPU"

mimeStubDir="$tmpDir/mimebin"
mkdir -p "$mimeStubDir" "$HOME/.local/share/applications"
cat >"$mimeStubDir/xdg-mime" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${MIME_STUB_LOG:-/dev/null}"
exit 0
STUB
chmod +x "$mimeStubDir/xdg-mime"
printf 'x\n' >"$HOME/.local/share/applications/adskidmgr-opener-live.desktop"
printf 'x\n' >"$HOME/.local/share/applications/adskidmgr-opener-recorded.desktop"
mimeLog="$tmpDir/mime.log"
(
    export PATH="$mimeStubDir:$PATH" MIME_STUB_LOG="$mimeLog"
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/95_uninstall.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    optRemoveSystemChanges=0 afiCurrentJournal=""
    uiInit >/dev/null 2>&1
    uninstallMimeDefault "x-scheme-handler/adskidmgr" "adskidmgr-opener-gone.desktop"
    uninstallMimeDefault "x-scheme-handler/adskidmgr" "adskidmgr-opener-recorded.desktop"
    uninstallMimeDefault "x-scheme-handler/adskidmgr" ""
) >/dev/null 2>&1
mimeCalls="$(cat "$mimeLog" 2>/dev/null || true)"
assertContains "$mimeCalls" "default adskidmgr-opener-live.desktop x-scheme-handler/adskidmgr" \
    "uninstall must fall back to an installed handler when the recorded one is gone"
assertContains "$mimeCalls" "default adskidmgr-opener-recorded.desktop x-scheme-handler/adskidmgr" \
    "uninstall must restore a recorded handler that still exists"
if grep -q "adskidmgr-opener-gone.desktop" "$mimeLog" 2>/dev/null; then
    fail "uninstall must not restore a handler whose desktop file no longer exists"
fi
pass "uninstall restores only existing MIME handlers"

# A handler that was kept while its desktop file existed must not survive as a
# dangling default once the desktop entries are gone.
mkdir -p "$tmpDir/mime-backup" "$HOME/.config"
mv "$HOME"/.local/share/applications/adskidmgr-opener-*.desktop "$tmpDir/mime-backup/" 2>/dev/null || true
mimeQueryDir="$tmpDir/mimebin2"
mkdir -p "$mimeQueryDir"
cat >"$mimeQueryDir/xdg-mime" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${MIME_STUB_LOG:-/dev/null}"
if [[ "$1" == "query" ]]; then
    printf '%s\n' "${MIME_CURRENT:-}"
fi
exit 0
STUB
chmod +x "$mimeQueryDir/xdg-mime"
mimeRepairLog="$tmpDir/mime-repair.log"
printf '[Default Applications]\nx-scheme-handler/adskidmgr=adskidmgr-opener-dead.desktop\n' \
    >"$HOME/.config/mimeapps.list"
(
    export PATH="$mimeQueryDir:$PATH" MIME_STUB_LOG="$mimeRepairLog" \
        MIME_CURRENT=adskidmgr-opener-dead.desktop
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/95_uninstall.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    optRemoveSystemChanges=0 afiCurrentJournal=""
    uiInit >/dev/null 2>&1
    uninstallRepairMimeHandlers
) >/dev/null 2>&1
if grep -q 'adskidmgr' "$HOME/.config/mimeapps.list"; then
    fail "a dangling adskidmgr handler must be dropped when no other handler is left"
fi
pass "uninstall drops a dangling MIME handler"

mv "$tmpDir/mime-backup"/*.desktop "$HOME/.local/share/applications/" 2>/dev/null || true
printf '[Default Applications]\nx-scheme-handler/adskidmgr=adskidmgr-opener-dead.desktop\n' \
    >"$HOME/.config/mimeapps.list"
: >"$mimeRepairLog"
(
    export PATH="$mimeQueryDir:$PATH" MIME_STUB_LOG="$mimeRepairLog" \
        MIME_CURRENT=adskidmgr-opener-dead.desktop
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/95_uninstall.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    optRemoveSystemChanges=0 afiCurrentJournal=""
    uiInit >/dev/null 2>&1
    uninstallRepairMimeHandlers
) >/dev/null 2>&1
assertContains "$(cat "$mimeRepairLog")" "default adskidmgr-opener-live.desktop x-scheme-handler/adskidmgr" \
    "a dangling handler must be reassigned to a surviving installation"
pass "uninstall reassigns a dangling MIME handler"

# Undo entries that a run leaves alone (flag not given) must be reported and kept
# in the archived manifest instead of vanishing with the installation.
pendingDir="$tmpDir/pending"
mkdir -p "$pendingDir" "$pendingDir/pfx"
pendingManifest="$pendingDir/manifest"
cat >"$pendingManifest" <<'MANIFEST'
id=20261203-999999-1
installDir=/tmp/gone
prefix=
undo.1=removePackages|apt|bzip2-doc libssl-dev
undo.2=removeUmuRuntime|/home/x/.local/share/umu
undo.3=removeFile|/usr/local/share/thing
MANIFEST
pendingOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/95_uninstall.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    optRemoveSystemChanges=0 optRemovePackages=0 afiCurrentJournal=""
    afiStateHome="$tmpDir/pending-state"
    afiInstallManifestFile=""
    uninstallManifest="$pendingManifest"
    uninstallId="20261203-999999-1"
    uninstallTargetDir="$pendingDir"
    exec 2>&1
    uninstallListUndo
    uninstallApplyUndo
    uninstallArchiveManifest
    uninstallPendingDetails
)"
assertContains "$pendingOutput" "remove packages (apt): bzip2-doc libssl-dev" \
    "a skipped package removal must be reported as pending"
assertContains "$pendingOutput" "remove the umu runtime" \
    "a skipped umu removal must be reported as pending"
assertContains "$pendingOutput" "20261203-999999-1.manifest" \
    "the pending list must point at the archived manifest"
pendingArchive="$tmpDir/pending-state/uninstalled/20261203-999999-1.manifest"
assertPresent "$pendingArchive" "the manifest must be archived before it is removed"
assertContains "$(cat "$pendingArchive")" "pending.1=remove packages (apt)" \
    "the archive must record what was not undone"
pass "pending undo actions are reported and archived"

cleanManifestDir="$tmpDir/clean-manifests"
mkdir -p "$cleanManifestDir"
printf 'id=abc\ninstallDir=/tmp/gone\npending.1=remove packages (apt): foo\n' \
    >"$cleanManifestDir/abc.manifest"
cleanWarn="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/98_status.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    afiCurrentJournal=""
    afiManifestDir="$cleanManifestDir"
    afiStateHome="$tmpDir/clean-state"
    exec 2>&1
    cleanWarnLostManifests
)"
assertContains "$cleanWarn" "pending undo action(s)" \
    "clean must warn before dropping a manifest with pending undos"
assertContains "$cleanWarn" "remove packages (apt): foo" \
    "the clean warning must name the pending actions"
mkdir -p "$tmpDir/clean-state/uninstalled"
cp "$cleanManifestDir/abc.manifest" "$tmpDir/clean-state/uninstalled/abc.manifest"
cleanQuiet="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/98_status.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    afiCurrentJournal=""
    afiManifestDir="$cleanManifestDir"
    afiStateHome="$tmpDir/clean-state"
    exec 2>&1
    cleanWarnLostManifests
)"
[[ -z "$cleanQuiet" ]] \
    || fail "clean must stay quiet when an archived manifest still holds the record"
pass "clean warns only when a manifest record would be lost"

offscreenPatch="$baseDir/resources/wine-patches/wine-offscreen-swap-sync.patch"
assertPresent "$offscreenPatch" "the Wine offscreen-swap patch must be bundled"
assertContains "$(cat "$offscreenPatch")" "x11drv_egl_surface_swap" \
    "the bundled patch must touch the EGL surface swap"
assertContains "$(cat "$offscreenPatch")" "p_eglSwapInterval" \
    "the bundled patch must force the swap interval for offscreen surfaces"
for bundled in "wine-offscreen-swap-sync.patch" "winex11-owned-toolwindow-not-fullscreen.patch" \
    "win32u-vulkan-wait-for-present.patch" "winex11-raise-managed-windows.patch" \
    "winex11-owned-tool-windows.patch" "server-expose-keep-owned-above-owner.patch" \
    "winex11-hide-dimmer-overlay.patch"; do
    assertPresent "$baseDir/resources/wine-patches/$bundled" \
        "the bundled Wine patch $bundled must be shipped"
done
assertContains "$(cat "$baseDir/lib/70_patch.sh")" "winex11-hide-dimmer-overlay.patch" \
    "the dimmer patch must be part of the bundled patch list"
assertContains "$(cat "$baseDir/lib/20_cli.sh")" "--no-dimmer" \
    "install --no-dimmer must stay documented in the help"
assertContains "$(cat "$baseDir/lib/80_build.sh")" "patchApplyBundled" \
    "the Wine build must apply the bundled patches"
assertContains "$(cat "$baseDir/lib/80_build.sh")" "patchRemoveObsoleteCaptionless" \
    "the Wine build must retire the captionless-popups patch it replaced"
assertContains "$(cat "$baseDir/resources/wine-patches/winex11-owned-tool-windows.patch")" \
    "WS_EX_TOOLWINDOW" \
    "owned tool windows must become managed windows"
assertContains "$(cat "$baseDir/resources/wine-patches/win32u-vulkan-wait-for-present.patch")" \
    "client_surface_present" \
    "the Vulkan present patch must target the offscreen blit"
pass "bundled Wine offscreen-swap patch"

aptStubLog="$tmpDir/apt-stub.log"
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/50_deps.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    optYes=1 afiCurrentJournal="" afiInstallManifestFile=""
    uiInit >/dev/null 2>&1
    asRoot() { printf '%s\n' "$*" >>"$aptStubLog"; }
    systemAptInstall "mixed" bash afi-nonexistent-package
    systemAptInstall "allinstalled" bash coreutils
) >/dev/null 2>&1
aptCalls="$(cat "$aptStubLog" 2>/dev/null || true)"
assertContains "$aptCalls" "afi-nonexistent-package" \
    "only the missing packages must be handed to apt-get"
if grep -qE 'apt-get install .*\bbash\b' "$aptStubLog" 2>/dev/null; then
    fail "installed packages must not be passed to apt-get"
fi
[[ "$(wc -l <"$aptStubLog" 2>/dev/null)" == "1" ]] \
    || fail "apt-get must not run when every package is already installed"
pass "apt only receives missing packages"

geoRuntime="$tmpDir/geo-runtime"
mkdir -p "$geoRuntime/share/wine/gecko"
geoOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/60_download.sh"
    source "$baseDir/lib/90_install.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    optOffline=1 afiCurrentJournal="" afiDownloadDir="$tmpDir/geo-dl"
    afiWineBuildDir="$geoRuntime"
    uiInit >/dev/null 2>&1
    installStageWineGecko && printf 'fetched'
)" || true
[[ -z "$geoOut" ]] \
    || fail "installStageWineGecko must not report success when the MSI is missing"
touch "$geoRuntime/share/wine/gecko/wine-gecko-2.47.4-x86_64.msi"
geoOut="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/60_download.sh"
    source "$baseDir/lib/90_install.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    optOffline=1 afiCurrentJournal="" afiDownloadDir="$tmpDir/geo-dl"
    afiWineBuildDir="$geoRuntime"
    uiInit >/dev/null 2>&1
    installStageWineGecko && printf 'present'
)" || true
[[ "$geoOut" == "present" ]] \
    || fail "installStageWineGecko must skip an already staged Gecko"
geoUrl="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/60_download.sh"
    printf "%s" "$afiWineGeckoUrl"
)"
assertContains "$geoUrl" "wine-gecko/2.47.4/wine-gecko-2.47.4-x86_64.msi" \
    "the Gecko addon must be pinned by URL"
assertContains "$(cat "$baseDir/lib/90_install.sh")" "installStageWineGecko" \
    "the wine-fix runtime must stage the Gecko addon"
pass "Wine Gecko addon staging"

waitConfigured="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiLauncherWaitInterval=0
    installLauncherConfigured() { return 0; }
    sleep 30 & passPid=$!
    installWaitForLauncher "$passPid" 1 && printf 'configured'
    kill "$passPid" 2>/dev/null || true
)" || true
[[ "$waitConfigured" == "configured" ]] \
    || fail "installWaitForLauncher must return as soon as the launcher is configured"
waitAlive="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiLauncherWaitInterval=0
    installLauncherConfigured() { return 1; }
    sleep 30 & passPid=$!
    installWaitForLauncher "$passPid" 2 || printf 'still-unconfigured'
    kill "$passPid" 2>/dev/null || true
)" || true
[[ "$waitAlive" == "still-unconfigured" ]] \
    || fail "installWaitForLauncher must give up after its attempts"
waitGone="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiLauncherWaitInterval=0
    installLauncherConfigured() { return 1; }
    installWaitForLauncher 999999 3 || printf 'process-gone'
)" || true
[[ "$waitGone" == "process-gone" ]] \
    || fail "installWaitForLauncher must stop when the installer process ends"
pass "client step stops waiting once the launcher is configured"

# The visible installer pass leaves streamer.exe behind, which keeps an
# unclosable "Autodesk Application Installer" window on screen. The cleanup must
# stop it, and must never touch a process of another prefix.
leftoverPfx="$tmpDir/leftover/pfx"
otherPfx="$tmpDir/leftover/other"
mkdir -p "$leftoverPfx" "$otherPfx"
env WINEPREFIX="$leftoverPfx" bash -c 'exec -a streamer.exe sleep 30' &
insidePid=$!
env WINEPREFIX="$otherPfx" bash -c 'exec -a streamer.exe sleep 30' &
outsidePid=$!
sleep 1
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    optDryRun=0 optQuiet=0 optVerbose=0 optJson=0 optNoColor=1 optLogFile=""
    afiCurrentJournal=""
    winePfx="$leftoverPfx"
    uiInit >/dev/null 2>&1
    installStopInstallerLeftovers
) >/dev/null 2>&1
sleep 1
if kill -0 "$insidePid" 2>/dev/null; then
    kill "$insidePid" 2>/dev/null || true
    fail "a leftover streamer of this prefix must be stopped"
fi
if ! kill -0 "$outsidePid" 2>/dev/null; then
    fail "a streamer belonging to another prefix must be left alone"
fi
kill "$outsidePid" 2>/dev/null || true
wait "$outsidePid" 2>/dev/null || true
pass "leftover installer processes are stopped per prefix"

launcherInstall="$tmpDir/launcher-install"
mkdir -p "$launcherInstall/bin" "$launcherInstall/logs"
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/20_cli.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallDir="$launcherInstall"
    afiInstallManifestFile=""
    afiCurrentJournal=""
    optDryRun=0
    winePfx="$tmpDir/launcher-prefix"
    wineBin="wine"
    wineServerBin="wineserver"
    wineUser="steamuser"
    protonDirectory=""
    protonPrefixDirectory="$tmpDir/launcher-prefix"
    protonUmu=0
    protonCommandPath=""
    steamClientPath=""
    uiInit
    installWriteLauncher
)
launcherScript="$launcherInstall/bin/autodesk_fusion_launcher.sh"
assertPresent "$launcherScript" "the launcher must be written"
bash -n "$launcherScript" || fail "the generated launcher must be valid bash"
assertContains "$(cat "$launcherScript")" "flock -n 8" \
    "the launcher must guard against a second concurrent instance"
assertContains "$(cat "$launcherScript")" '"$startedAt"' \
    "the launcher must pass the start time to the diagnostics helper"
assertContains "$(cat "$launcherScript")" "afi-launcher-version=" \
    "the launcher must carry a version marker so the install step can refresh it"
if grep -qF "AFI_START_IDENTITY" "$launcherScript"; then
    fail "the launcher must not carry the obsolete AFI_START_IDENTITY workaround"
fi
assertContains "$(cat "$launcherScript")" "FusionLauncher.exe" \
    "the launcher must prefer the configured FusionLauncher.exe"
assertContains "$(cat "$launcherScript")" "UMU_CONTAINER_NSENTER=1" \
    "the launcher must let the container publish its callback bus"
assertContains "$(cat "$launcherScript")" "WINESERVER=" \
    "the launcher must know the wineserver binary"
assertContains "$(cat "$launcherScript")" "winedevice.exe" \
    "the launcher must clean up leftover winedevice processes"
if grep -qF "AFI_NO_DIMMER" "$launcherScript"; then
    fail "the launcher must not export AFI_NO_DIMMER unless --no-dimmer was requested"
fi
idmScript="$launcherInstall/bin/autodesk_fusion_idm.sh"
assertPresent "$idmScript" "the callback handler must be written"
bash -n "$idmScript" || fail "the generated callback handler must be valid bash"
assertContains "$(cat "$idmScript")" "steam-runtime-launch-client" \
    "the callback handler must re-enter the running container"
assertContains "$(cat "$idmScript")" "runinprefix" \
    "the callback handler must use the container's runinprefix verb"
assertContains "$(cat "$idmScript")" 'busName' \
    "the callback handler must look up the container bus name"
assertContains "$(cat "$idmScript")" 'archDir' \
    "the callback handler must pick the launch client matching the host architecture"

dimmerInstall="$tmpDir/dimmer-install"
mkdir -p "$dimmerInstall/bin" "$dimmerInstall/logs"
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/20_cli.sh"
    source "$baseDir/lib/30_state.sh"
    afiRepoUrl="https://example.invalid"
    source "$baseDir/lib/70_patch.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallDir="$dimmerInstall"
    afiInstallManifestFile=""
    afiCurrentJournal=""
    optDryRun=0
    optNoDimmer=1
    winePfx="$tmpDir/dimmer-prefix"
    wineBin="$tmpDir/dimmer-wine/bin/wine"
    wineServerBin="wineserver"
    wineUser="steamuser"
    protonDirectory=""
    protonPrefixDirectory="$tmpDir/dimmer-prefix"
    protonUmu=0
    protonCommandPath=""
    steamClientPath=""
    uiInit
    installWriteLauncher
)
dimmerScript="$dimmerInstall/bin/autodesk_fusion_launcher.sh"
assertPresent "$dimmerScript" "--no-dimmer must still produce a launcher"
bash -n "$dimmerScript" || fail "the --no-dimmer launcher must be valid bash"
assertContains "$(cat "$dimmerScript")" "AFI_NO_DIMMER=1" \
    "--no-dimmer must make the launcher export AFI_NO_DIMMER"
assertContains "$(cat "$dimmerScript")" "export AFI_NO_DIMMER" \
    "--no-dimmer must export AFI_NO_DIMMER, not only set it"

dimmerManifest="$dimmerInstall/.installer.manifest"
printf 'system.dimmer=hidden\n' >"$dimmerManifest"
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/20_cli.sh"
    source "$baseDir/lib/30_state.sh"
    afiRepoUrl="https://example.invalid"
    source "$baseDir/lib/70_patch.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallDir="$dimmerInstall"
    afiInstallManifestFile="$dimmerManifest"
    afiWorkManifestFile=""
    afiCurrentJournal=""
    optDryRun=0
    optNoDimmer=0
    optDimmer=0
    winePfx="$tmpDir/dimmer-prefix"
    wineBin="$tmpDir/dimmer-wine/bin/wine"
    wineServerBin="wineserver"
    wineUser="steamuser"
    protonDirectory=""
    protonPrefixDirectory="$tmpDir/dimmer-prefix"
    protonUmu=0
    protonCommandPath=""
    steamClientPath=""
    uiInit
    installWriteLauncher
)
assertContains "$(cat "$dimmerScript")" "AFI_NO_DIMMER=1" \
    "a recorded --no-dimmer must survive a launcher regeneration without the flag"
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/10_ui.sh"
    source "$baseDir/lib/20_cli.sh"
    source "$baseDir/lib/30_state.sh"
    afiRepoUrl="https://example.invalid"
    source "$baseDir/lib/70_patch.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallDir="$dimmerInstall"
    afiInstallManifestFile="$dimmerManifest"
    afiWorkManifestFile=""
    afiCurrentJournal=""
    optDryRun=0
    optNoDimmer=0
    optDimmer=1
    winePfx="$tmpDir/dimmer-prefix"
    wineBin="$tmpDir/dimmer-wine/bin/wine"
    wineServerBin="wineserver"
    wineUser="steamuser"
    protonDirectory=""
    protonPrefixDirectory="$tmpDir/dimmer-prefix"
    protonUmu=0
    protonCommandPath=""
    steamClientPath=""
    uiInit
    installWriteLauncher
)
if grep -q '^AFI_NO_DIMMER=1' "$dimmerScript"; then
    fail "--dimmer must drop AFI_NO_DIMMER from the launcher"
fi

dimmerWineRoot="$tmpDir/dimmer-wine"
mkdir -p "$dimmerWineRoot/bin" "$dimmerWineRoot/lib/wine/x86_64-unix"
touch "$dimmerWineRoot/bin/wine"
if (
    source "$baseDir/lib/00_meta.sh"
    afiRepoUrl="https://example.invalid"
    source "$baseDir/lib/70_patch.sh"
    patchWineHasDimmerSupport "$dimmerWineRoot/bin/wine"
); then
    fail "a Wine build without the patch must not report dimmer support"
fi
printf 'afi_is_dimmer\n' >"$dimmerWineRoot/lib/wine/x86_64-unix/winex11.so"
if command -v strings >/dev/null 2>&1; then
    # Run under the entrypoint's options: with `pipefail`, `strings | grep -q`
    # reported 141 (SIGPIPE) and a patched runtime looked unpatched.
    (
        set -Eeuo pipefail
        source "$baseDir/lib/00_meta.sh"
        afiRepoUrl="https://example.invalid"
        source "$baseDir/lib/70_patch.sh"
        patchWineHasDimmerSupport "$dimmerWineRoot/bin/wine"
    ) || fail "a Wine build carrying the patch must report dimmer support under pipefail"
    # A stripped build keeps only the literal, so that has to count as well.
    printf 'AFI_NO_DIMMER\n' >"$dimmerWineRoot/lib/wine/x86_64-unix/winex11.so"
    (
        set -Eeuo pipefail
        source "$baseDir/lib/00_meta.sh"
        afiRepoUrl="https://example.invalid"
        source "$baseDir/lib/70_patch.sh"
        patchWineHasDimmerSupport "$dimmerWineRoot/bin/wine"
    ) || fail "the AFI_NO_DIMMER literal alone must report dimmer support"
fi
pass "--no-dimmer launcher flag and runtime support check"


desktopCheckOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallDir="$launcherInstall"
    afiInstallManifestFile=""
    optNoDimmer=0
    optDimmer=0
    installDesktopCheck && printf 'current' || true
)"
[[ "$desktopCheckOutput" == "current" ]] \
    || fail "installDesktopCheck must accept a freshly generated launcher"

printf 'system.dimmer=hidden\n' >"$tmpDir/desktop-manifest"
desktopCheckOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallDir="$launcherInstall"
    afiInstallManifestFile="$tmpDir/desktop-manifest"
    optNoDimmer=0
    optDimmer=0
    installDesktopCheck && printf 'current' || true
)"
[[ -z "$desktopCheckOutput" ]] \
    || fail "installDesktopCheck must reject a launcher that lost the stored --no-dimmer"

sed -i '/afi-launcher-version=/d' "$launcherScript"
assertContains "$(cat "$launcherScript")" "sessionWatchdog" \
    "the launcher must end the session once Fusion has closed"
assertContains "$(cat "$launcherScript")" "notify-send" \
    "the launcher must report a held lock to the user"

desktopCheckOutput="$(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/30_state.sh"
    source "$baseDir/lib/90_install.sh"
    afiInstallDir="$launcherInstall"
    afiInstallManifestFile=""
    optNoDimmer=0
    optDimmer=0
    installDesktopCheck && printf 'current' || true
)"
[[ -z "$desktopCheckOutput" ]] \
    || fail "installDesktopCheck must reject a launcher without the version marker"
pass "launcher single-instance guard"

iniPrefix="$tmpDir/ini-prefix"
iniDir="$iniPrefix/drive_c/Program Files/Autodesk/webdeploy/production/abc"
iniPath="$iniDir/FusionLauncher.exe.ini"
mkdir -p "$iniDir"
printf 'This is a place-holder file which is intended to be updated by the streamer.\n' \
    | iconv -f UTF-8 -t UTF-16 >"$iniPath"
iniStatus=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$iniPrefix"
    installLauncherConfigured
) || iniStatus=$?
[[ "$iniStatus" -ne 0 ]] || fail "a placeholder launcher ini must not count as configured"

printf '[Launcher]\nstream = production\ncmd = ""C:\\Program Files\\Autodesk\\webdeploy\\production\\abc\\Fusion360.exe""\n' \
    | iconv -f UTF-8 -t UTF-16 >"$iniPath"
iniStatus=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$iniPrefix"
    installLauncherConfigured
) || iniStatus=$?
[[ "$iniStatus" -eq 0 ]] || fail "a configured launcher ini must be accepted"

printf '' >"$iniDir/Fusion360.exe"
clientStatus=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$iniPrefix"
    installClientCheck
) || clientStatus=$?
[[ "$clientStatus" -eq 0 ]] \
    || fail "installClientCheck must accept a configured launcher with Fusion360.exe present"

rm -f "$iniDir/Fusion360.exe"
clientStatus=0
(
    source "$baseDir/lib/00_meta.sh"
    source "$baseDir/lib/90_install.sh"
    winePfx="$iniPrefix"
    installClientCheck
) || clientStatus=$?
[[ "$clientStatus" -ne 0 ]] \
    || fail "installClientCheck must re-run the client step when Fusion360.exe is missing"
pass "launcher configuration detection"

fixturePrefix="$installDir/wineprefixes/default"
mkdir -p "$installDir/.installer" "$fixturePrefix" "$appsDir"
printf 'payload\n' >"$installDir/created.txt"
printf 'desktop\n' >"$appsDir/autodesk-fusion-smoke.desktop"
printf 'idm\n' >"$appsDir/adskidmgr-opener-smoke.desktop"
cat >"$installDir/.installer/manifest" <<EOF
schema=1
id=smoke
scriptVersion=3.0.0-dev
state=installed
installDir=$installDir
workDir=$workDir
runtime=wine
protonVersion=
prefix=$fixturePrefix
file.$installDir/created.txt=created|abc
file.$appsDir/autodesk-fusion-smoke.desktop=created|abc
undo.1=removeFile|$installDir/created.txt
undo.2=removeFile|$appsDir/autodesk-fusion-smoke.desktop
undo.3=mimeDefault|x-scheme-handler/adskidmgr|
EOF
printf 'smoke\tinstalled\twine\t%s\t2026-01-01T00:00:00+00:00\n' "$installDir" \
    >"$XDG_STATE_HOME/autodesk-fusion/registry"

uninstallDryOutput="$("$installer" uninstall --dir "$installDir" --dry-run --yes 2>&1)"
assertContains "$uninstallDryOutput" "would uninstall smoke" "uninstall dry-run plan"
assertPresent "$installDir" "uninstall dry-run must not remove the installation"
pass "uninstall dry-run"

uninstallOutput="$("$installer" uninstall --dir "$installDir" --yes 2>&1)"
assertContains "$uninstallOutput" "Result: success" "uninstall result"
assertMissing "$installDir" "uninstall must remove the installation"
assertMissing "$appsDir/autodesk-fusion-smoke.desktop" "uninstall must remove desktop files"
assertPresent "$XDG_STATE_HOME/autodesk-fusion/uninstalled/smoke.manifest" \
    "uninstall must archive the manifest"
[[ "$(wc -l <"$XDG_STATE_HOME/autodesk-fusion/registry")" -eq 0 ]] \
    || fail "uninstall must remove the registry entry"
pass "uninstall"

mkdir -p "$workDir/fusion-wine-build" "$workDir/downloads" "$workDir/logs" "$workDir/reports" "$workDir/manifests"
"$installer" clean --all --yes >/tmp/afi-smoke-clean.out 2>&1 \
    || fail "clean must succeed"
assertMissing "$workDir/fusion-wine-build" "clean must remove build artifacts"
assertMissing "$workDir/downloads" "clean must remove the cache"
assertMissing "$workDir/reports" "clean must remove reports"
pass "clean"

badInstall="$tmpDir/bad-install"
mkdir -p "$badInstall/.installer" "$appsDir"
cat >"$badInstall/.installer/manifest" <<EOF
schema=1
id=bad
state=installed
installDir=$badInstall
workDir=$workDir
runtime=wine
prefix=$badInstall/missing-prefix
EOF
set +e
doctorOutput="$("$installer" doctor --dir "$badInstall" 2>&1)"
doctorStatus=$?
set -e
[[ "$doctorStatus" -eq 1 ]] || fail "doctor must report missing runtime state"
assertContains "$doctorOutput" "Wine prefix is missing" "doctor prefix warning"
changesInstall="$tmpDir/changes-install"
mkdir -p "$changesInstall/.installer" "$changesInstall/bin" "$changesInstall/artifacts/wine"
printf 'tool\n' >"$changesInstall/bin/tool"
printf 'edited\n' >"$changesInstall/prefix-settings.xml"
changesHash="$(sha256sum "$changesInstall/bin/tool" | awk '{ print $1 }')"
{
    printf 'id=changes-demo\n'
    printf 'installDir=%s\n' "$changesInstall"
    printf 'runtime=wine-fix\n'
    printf 'prefix=%s/prefix\n' "$changesInstall"
    printf 'schema=1\n'
    printf 'createdAt=2026-12-03T18:16:23+01:00\n'
    printf 'step.dependencies=done|2026-12-03T18:16:23+01:00\n'
    printf 'step.downloads=done|2026-12-03T18:17:31+01:00\n'
    printf 'file.%s/bin/tool=created|%s\n' "$changesInstall" "$changesHash"
    printf 'file.%s/prefix-settings.xml=modified|deadbeef\n' "$changesInstall"
    printf 'artifact.%s/artifacts/wine=created\n' "$changesInstall"
    printf 'pkg.zlib1g-dev=installed\n'
    printf 'system.runtime=patched Wine\n'
    printf 'undo.1=mimeDefault|x-scheme-handler/adskidmgr|opener-changes-demo.desktop\n'
} >"$changesInstall/.installer/manifest"

changesJournalDir="$XDG_STATE_HOME/autodesk-fusion/journal"
mkdir -p "$changesJournalDir"
{
    printf '2026-12-03T18:16:23+01:00\tchanges-demo\tstep\tdependencies\tdone\n'
    printf '2026-12-03T18:16:30+01:00\tchanges-demo\tpackage\tinstalled\tzlib1g-dev\n'
    printf '2026-12-03T18:17:40+01:00\tchanges-demo\tstep\tdownloads\tdone\n'
    printf '2026-12-03T18:17:41+01:00\tchanges-demo\tfile\tcreated\t%s/bin/tool\n' "$changesInstall"
} >"$changesJournalDir/20261203-181623-1.journal"

changesOutput="$("$installer" show-changes --dir "$changesInstall" --disable-pager 2>&1)"
assertContains "$changesOutput" "changes-demo · wine-fix · $changesInstall" \
    "show-changes must print the installation header"
assertContains "$changesOutput" "Steps (2)" "show-changes must group the steps"
assertContains "$changesOutput" "apt package groups" \
    "show-changes must describe the steps"
assertContains "$changesOutput" "Files (2 — 1 created, 1 modified)" \
    "show-changes must group files by action"
assertContains "$changesOutput" "Packages (1 — 1 installed)" \
    "show-changes must group packages"
assertContains "$changesOutput" "Undo actions (1)" \
    "show-changes must list the undo actions"
assertContains "$changesOutput" "mimeDefault" \
    "show-changes must name the undo action"
[[ "$changesOutput" != *"[ok]"* ]] \
    || fail "show-changes must not verify hashes without --with-journal"

changesVerbose="$("$installer" show-changes --dir "$changesInstall" --verbose --disable-pager 2>&1)"
assertContains "$changesVerbose" "2026-12-03T18:16:23+01:00" \
    "show-changes --verbose must print full timestamps"
assertContains "$changesVerbose" "$changesHash" \
    "show-changes --verbose must print the recorded hash"

changesJournal="$("$installer" show-changes --dir "$changesInstall" --with-journal --disable-pager 2>&1)"
assertContains "$changesJournal" "[ok]" \
    "show-changes --with-journal must mark unchanged files"
assertContains "$changesJournal" "[changed]" \
    "show-changes --with-journal must mark modified files"
assertContains "$changesJournal" "downloads" \
    "show-changes --with-journal must attribute records to their step"

changesJson="$("$installer" show-changes --dir "$changesInstall" --with-journal --json 2>&1)"
assertContains "$changesJson" '"installations":[{"id":"changes-demo"' \
    "show-changes --json must wrap the installation"
assertContains "$changesJson" '"drift":"ok"' \
    "show-changes --json must include the drift marker"
if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$changesJson" | python3 -m json.tool >/dev/null \
        || fail "show-changes --json must emit valid JSON"
fi

set +e
"$installer" show-changes --dir "$changesInstall" --all >/dev/null 2>&1
changesConflict=$?
set -e
[[ "$changesConflict" -eq 2 ]] || fail "--dir and --all must be rejected for show-changes"

changesEmpty="$tmpDir/changes-empty"
mkdir -p "$changesEmpty"
set +e
changesEmptyOutput="$("$installer" show-changes --dir "$changesEmpty" --disable-pager 2>&1)"
changesEmptyStatus=$?
set -e
[[ "$changesEmptyStatus" -eq 1 ]] || fail "show-changes must fail without a manifest"
assertContains "$changesEmptyOutput" "No manifest in $changesEmpty" \
    "show-changes must warn about a missing manifest"
pass "show-changes rendering, journal and JSON"


pass "doctor failure reporting"

printf 'All smoke tests passed (%d).\n' "$passCount"

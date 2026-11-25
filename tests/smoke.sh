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
pass "status JSON"

installOutput="$("$installer" install --dry-run --yes --dir "$installDir" 2>&1)"
assertContains "$installOutput" "Result: dry-run" "install dry-run result"
assertMissing "$installDir" "install dry-run must not create the install directory"
pass "install dry-run"

protonOutput="$("$installer" build proton --dry-run --yes 2>&1)"
assertContains "$protonOutput" "SteamRT" "container Proton dry-run"
pass "container proton dry-run"

buildModeStatus=0
buildModeOutput="$("$installer" build proton --build-mode=container --dry-run --yes 2>&1)" \
    || buildModeStatus=$?
[[ "$buildModeStatus" -eq 2 ]] \
    || fail "--build-mode must be rejected with exit code 2 (got $buildModeStatus)"
assertContains "$buildModeOutput" "--build-mode was removed" "--build-mode removal message"
pass "--build-mode rejected"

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
pass "doctor failure reporting"

printf 'All smoke tests passed (%d).\n' "$passCount"

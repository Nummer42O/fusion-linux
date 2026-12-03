# shellcheck shell=bash
# shellcheck disable=SC2154
# shellcheck disable=SC2034
#
# Manifest-driven uninstallation and undo handling.
#

uninstallTargetDir=""
uninstallManifest=""
uninstallId=""
uninstallPrefix=""
uninstallUndoEntries=()
uninstallPendingUndo=()

function uninstallLoadManifest {
    local dir="$1"

    uninstallTargetDir="$dir"
    uninstallManifest="$dir/.installer/manifest"

    [[ -f "$uninstallManifest" ]] \
        || die "No installation manifest found: $uninstallManifest" \
            "$afiExitError" \
            "Use --dir with an installation created by this installer."

    afiInstallManifestFile="$uninstallManifest"
    uninstallId="$(stateManifestGet id)"

    [[ -n "$uninstallId" ]] \
        || die "Manifest has no installation ID: $uninstallManifest" "$afiExitError"

    afiInstallId="$uninstallId"
    afiWorkManifestFile="$afiManifestDir/$uninstallId.manifest"
    uninstallPrefix="$(stateManifestGet prefix)"

    if [[ -z "$uninstallPrefix" ]]; then
        if [[ -d "$dir/wineprefixes/default" ]]; then
            uninstallPrefix="$dir/wineprefixes/default"
        elif [[ -d "$dir/protonprefix/pfx" ]]; then
            uninstallPrefix="$dir/protonprefix/pfx"
        fi
    fi
}

function uninstallListUndo {
    mapfile -t uninstallUndoEntries < <(
        grep -E '^undo\.[0-9]+=' "$uninstallManifest" 2>/dev/null \
            | sort -t. -k2,2n
    )
}

# Undo entries this run deliberately left alone because the matching flag was
# not given. They stay valid, so they are listed before the manifest goes away
# and written into the archived copy.
function uninstallRecordPending {
    uninstallPendingUndo+=("$1")
}

function uninstallPendingDetails {
    local archiveFile="$afiStateHome/uninstalled/$uninstallId.manifest"
    local action

    ((${#uninstallPendingUndo[@]} > 0)) || return 0

    logWarn "${#uninstallPendingUndo[@]} recorded action(s) were not undone:"
    for action in "${uninstallPendingUndo[@]}"; do
        logWarn "  - $action"
    done
    logWarn "They stay recorded in $archiveFile"
}

function uninstallIsUserPath {
    local path="$1"
    [[ "$path" == "$uninstallTargetDir"/* \
        || "$path" == "$HOME/.local/share/applications/"* ]]
}

function uninstallRemoveFile {
    local path="$1"

    [[ -n "$path" ]] || return 0
    if ((optDryRun == 1)); then
        summaryAddFile "removed" "$path"
        logInfo "[dry-run] remove $path"
        return 0
    fi

    [[ -e "$path" ]] || return 0
    if uninstallIsUserPath "$path"; then
        rm -f -- "$path"
    else
        asRoot rm -f -- "$path"
    fi
    summaryAddFile "removed" "$path"
    stateJournal "uninstall" "removed" "$path"
}

function uninstallRestoreFile {
    local path="$1"
    local backup="$2"

    if ((optDryRun == 1)); then
        logInfo "[dry-run] restore $path from $backup"
        return 0
    fi

    if [[ ! -e "$backup" ]]; then
        logWarn "Backup is missing, cannot restore $path: $backup"
        return 0
    fi

    if uninstallIsUserPath "$path"; then
        cp -a -- "$backup" "$path" || logWarn "Could not restore $path"
    else
        asRoot cp -a -- "$backup" "$path" || logWarn "Could not restore $path"
    fi
    summaryAddFile "modified" "$path"
    stateJournal "uninstall" "restored" "$path"
}

# Checks whether another registered installation still uses the given pyenv
# Python version, so a shared interpreter is never removed.
function uninstallPythonInUse {
    local version="$1"
    local id state runtime dir updatedAt
    local manifest

    [[ -n "$version" && -s "$afiRegistryFile" ]] || return 1

    while IFS=$'\t' read -r id state runtime dir updatedAt; do
        [[ -n "$id" && "$id" != "$uninstallId" && -n "$dir" ]] || continue
        manifest="$dir/.installer/manifest"
        [[ -f "$manifest" ]] || continue
        [[ "$(stateManifestGet pythonVersion "$manifest")" == "$version" ]] \
            && return 0
    done <"$afiRegistryFile"

    return 1
}

function uninstallRemovePyenvVersion {
    local version="$1"
    local root="$2"
    local versionDir
    local pyenvBin

    ((optRemoveSystemChanges == 1)) || return 0
    [[ -n "$version" && -n "$root" ]] || return 0

    versionDir="$root/versions/$version"
    [[ "$versionDir" == "$root/versions/"* ]] || return 0
    [[ -d "$versionDir" ]] || return 0

    if uninstallPythonInUse "$version"; then
        logWarn "Keeping pyenv Python $version: another installation still uses it."
        return 0
    fi

    if ((optDryRun == 1)); then
        logInfo "[dry-run] remove pyenv Python $version from $root"
        return 0
    fi

    pyenvBin="$(PYENV_ROOT="$root" pythonFindPyenv || true)"
    if [[ -n "$pyenvBin" ]]; then
        PYENV_ROOT="$root" "$pyenvBin" uninstall --force "$version" \
            >/dev/null 2>&1 || true
    fi

    if [[ -d "$versionDir" ]]; then
        rm -rf -- "$versionDir" \
            || logWarn "Could not remove pyenv Python: $versionDir"
    fi

    summaryAddSystem "removed pyenv Python $version"
    stateJournal "uninstall" "python-removed" "$versionDir"
}

function uninstallUmuRuntimeInUse {
    local runtimePath="$1"
    local id state runtime dir updatedAt
    local manifest

    [[ -n "$runtimePath" && -s "$afiRegistryFile" ]] || return 1

    while IFS=$'\t' read -r id state runtime dir updatedAt; do
        [[ -n "$id" && "$id" != "$uninstallId" && -n "$dir" ]] || continue
        manifest="$dir/.installer/manifest"
        [[ -f "$manifest" ]] || continue
        [[ "$(stateManifestGet umuRuntimePath "$manifest")" == "$runtimePath" ]] \
            && return 0
    done <"$afiRegistryFile"

    return 1
}

function uninstallRemoveUmuRuntime {
    local runtimePath="$1"
    local expectedBase

    ((optRemoveSystemChanges == 1)) || return 0
    [[ -n "$runtimePath" ]] || return 0

    expectedBase="${XDG_DATA_HOME:-$HOME/.local/share}/umu"
    [[ "$runtimePath" == "$expectedBase" ]] || return 0
    [[ -d "$runtimePath" ]] || return 0

    if uninstallUmuRuntimeInUse "$runtimePath"; then
        logWarn "Keeping the umu runtime: another installation still uses it."
        return 0
    fi

    if ((optDryRun == 1)); then
        logInfo "[dry-run] remove the umu runtime: $runtimePath"
        return 0
    fi

    rm -rf -- "$runtimePath" \
        || logWarn "Could not remove the umu runtime: $runtimePath"
    summaryAddSystem "removed the umu runtime: $runtimePath"
    stateJournal "uninstall" "umu-runtime-removed" "$runtimePath"
}

function uninstallRemovePackages {
    local manager="$1"
    local packages="$2"
    local packageList=()
    local package

    [[ "$manager" == "apt" ]] || return 0
    ((optRemovePackages == 1)) || return 0

    read -r -a packageList <<<"$packages"
    ((${#packageList[@]} > 0)) || return 0

    if ((optDryRun == 1)); then
        logInfo "[dry-run] apt-get remove -y ${packageList[*]}"
        return 0
    fi

    asRoot env DEBIAN_FRONTEND=noninteractive apt-get remove -y "${packageList[@]}" \
        || logWarn "Could not remove packages: ${packageList[*]}"
    for package in "${packageList[@]}"; do
        summaryAddPackage "removed" "$package"
    done
    stateJournal "uninstall" "packages-removed" "${packageList[*]}"
}

function uninstallRemoveArchitecture {
    local arch="$1"

    ((optRemoveSystemChanges == 1)) || return 0
    if ((optDryRun == 1)); then
        logInfo "[dry-run] dpkg --remove-architecture $arch"
        return 0
    fi

    asRoot dpkg --remove-architecture "$arch" \
        || logWarn "Could not remove architecture $arch; i386 packages may still be installed."
    stateJournal "uninstall" "architecture-removed" "$arch"
}

function uninstallDisableService {
    local service="$1"

    ((optRemoveSystemChanges == 1)) || return 0
    if ((optDryRun == 1)); then
        logInfo "[dry-run] systemctl disable --now $service"
        return 0
    fi

    asRoot systemctl disable --now "$service" \
        || logWarn "Could not disable service: $service"
    stateJournal "uninstall" "service-disabled" "$service"
}

function uninstallGsettings {
    local schema="$1"
    local key="$2"
    local oldValue="$3"

    ((optRemoveSystemChanges == 1)) || return 0
    if ((optDryRun == 1)); then
        logInfo "[dry-run] restore gsettings $schema $key"
        return 0
    fi

    if [[ -z "$oldValue" ]]; then
        gsettings reset "$schema" "$key" 2>/dev/null || true
    else
        gsettings set "$schema" "$key" "$oldValue" 2>/dev/null || true
    fi
    stateJournal "uninstall" "gsettings-restored" "$schema.$key"
}

function uninstallClearMimeHandler {
    local scheme="$1"
    local file
    local tmp

    for file in "$HOME/.config/mimeapps.list" \
        "$HOME/.local/share/applications/mimeapps.list"; do
        [[ -f "$file" ]] || continue
        grep -q "^${scheme}=" "$file" || continue

        tmp="$file.tmp.$$"
        awk -v prefix="${scheme}=" 'index($0, prefix) != 1' "$file" >"$tmp" \
            && mv -f -- "$tmp" "$file"
        summaryAddFile "modified" "$file"
        stateJournal "uninstall" "mime-entry-removed" "$scheme"
    done
}

function uninstallMimeDefault {
    local scheme="$1"
    local oldHandler="$2"
    local current=""
    local candidate=""
    local -a candidates=()

    if ((optRemoveSystemChanges != 1)) && [[ "$scheme" != "x-scheme-handler/adskidmgr" ]]; then
        return 0
    fi

    if ((optDryRun == 1)); then
        logInfo "[dry-run] restore MIME handler for $scheme"
        return 0
    fi

    # Only restore a handler whose desktop file still exists. Restoring one that
    # was removed together with an earlier installation would write a dangling
    # entry into mimeapps.list.
    if [[ -n "$oldHandler" && -f "$HOME/.local/share/applications/$oldHandler" ]]; then
        xdg-mime default "$oldHandler" "$scheme" 2>/dev/null || true
        stateJournal "uninstall" "mime-restored" "$scheme"
        return 0
    fi

    current="$(xdg-mime query default "$scheme" 2>/dev/null || true)"
    if [[ -n "$current" && -f "$HOME/.local/share/applications/$current" ]]; then
        logInfo "Keeping the current $scheme handler: $current"
        return 0
    fi

    # Fall back to another handler that is still installed for this scheme.
    if [[ "$scheme" == "x-scheme-handler/adskidmgr" ]]; then
        for candidate in "$HOME"/.local/share/applications/adskidmgr-opener-*.desktop; do
            [[ -f "$candidate" ]] || continue
            candidates+=("$candidate")
        done
    fi

    if ((${#candidates[@]} > 0)); then
        candidate="$(basename "${candidates[0]}")"
        xdg-mime default "$candidate" "$scheme" 2>/dev/null || true
        logInfo "Using the remaining $scheme handler: $candidate"
        stateJournal "uninstall" "mime-reassigned" "$scheme"
        return 0
    fi

    if [[ -z "$oldHandler" ]]; then
        uninstallClearMimeHandler "$scheme"
        stateJournal "uninstall" "mime-restored" "$scheme"
        return 0
    fi

    logWarn "The recorded $scheme handler is gone and no other handler is installed."
}

function uninstallApplyUndo {
    local raw
    local entry
    local action
    local a
    local b
    local c

    for raw in "${uninstallUndoEntries[@]}"; do
        entry="${raw#*=}"
        entry="$(printf '%b' "$entry")"
        IFS='|' read -r action a b c <<<"$entry"

        case "$action" in
            removeFile)
                if uninstallIsUserPath "$a" || ((optRemoveSystemChanges == 1)); then
                    uninstallRemoveFile "$a"
                else
                    uninstallRecordPending "remove $a"
                    logDebug "Skipping system file removal (use --remove-system-changes): $a"
                fi
                ;;
            restoreFile)
                if uninstallIsUserPath "$a" || ((optRemoveSystemChanges == 1)); then
                    uninstallRestoreFile "$a" "$b"
                else
                    uninstallRecordPending "restore $a"
                    logDebug "Skipping system file restore (use --remove-system-changes): $a"
                fi
                ;;
            removePyenvVersion)
                if ((optRemoveSystemChanges == 1)); then
                    uninstallRemovePyenvVersion "$a" "$b"
                else
                    uninstallRecordPending "remove pyenv Python $a"
                fi
                ;;
            removeUmuRuntime)
                if ((optRemoveSystemChanges == 1)); then
                    uninstallRemoveUmuRuntime "$a"
                else
                    uninstallRecordPending "remove the umu runtime $a"
                fi
                ;;
            removePackages)
                if ((optRemovePackages == 1)); then
                    uninstallRemovePackages "$a" "$b"
                elif [[ "$a" == "apt" ]]; then
                    uninstallRecordPending "remove packages ($a): $b"
                fi
                ;;
            removeArchitecture)
                if ((optRemoveSystemChanges == 1)); then
                    uninstallRemoveArchitecture "$a"
                else
                    uninstallRecordPending "remove architecture $a"
                fi
                ;;
            disableService)
                if ((optRemoveSystemChanges == 1)); then
                    uninstallDisableService "$a"
                else
                    uninstallRecordPending "disable service $a"
                fi
                ;;
            gsettingsSet)
                if ((optRemoveSystemChanges == 1)); then
                    uninstallGsettings "$a" "$b" "$c"
                else
                    uninstallRecordPending "revert gsettings $a=$b"
                fi
                ;;
            mimeDefault)
                uninstallMimeDefault "$a" "$b"
                ;;
            *)
                logWarn "Unknown undo action: $action"
                ;;
        esac
    done
}

function uninstallRemoveDesktopEntries {
    local line
    local key
    local path

    [[ -f "$uninstallManifest" ]] || return 0

    while IFS= read -r line; do
        key="${line%%=*}"
        path="${key#file.}"
        [[ "$path" == "$HOME/.local/share/applications/"* ]] || continue
        uninstallRemoveFile "$path"
    done <"$uninstallManifest"

    if ((optDryRun == 0)); then
        update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
    fi
}

# A handler that was kept while its desktop file still existed can be dangling by
# the time the desktop entries are gone. A broken default is wrong regardless of
# --remove-system-changes, so point the scheme at a surviving handler or drop the
# entry entirely.
function uninstallRepairMimeHandlers {
    local scheme="x-scheme-handler/adskidmgr"
    local current=""
    local candidate

    ((optDryRun == 1)) && return 0

    current="$(xdg-mime query default "$scheme" 2>/dev/null || true)"
    [[ -n "$current" ]] || return 0
    [[ -f "$HOME/.local/share/applications/$current" ]] && return 0

    for candidate in "$HOME"/.local/share/applications/adskidmgr-opener-*.desktop; do
        [[ -f "$candidate" ]] || continue
        candidate="$(basename -- "$candidate")"
        xdg-mime default "$candidate" "$scheme" 2>/dev/null || true
        logInfo "Reassigned $scheme to $candidate"
        stateJournal "uninstall" "mime-reassigned" "$scheme"
        return 0
    done

    uninstallClearMimeHandler "$scheme"
    logInfo "Removed the dangling $scheme handler: $current"
}

function uninstallRemoveInstallDir {
    local dir="$1"
    local tmp

    if ((optDryRun == 1)); then
        logInfo "[dry-run] remove install directory $dir"
        return 0
    fi

    if ((optKeepPrefix == 1)) && [[ -n "$uninstallPrefix" \
        && "$uninstallPrefix" == "$dir"/* && -d "$uninstallPrefix" ]]; then
        tmp="$(mktemp -d)"
        mv -- "$uninstallPrefix" "$tmp/prefix"
        rm -rf -- "$dir"
        ensureDir "$(dirname -- "$uninstallPrefix")"
        mv -- "$tmp/prefix" "$uninstallPrefix"
        rmdir -- "$tmp"
        stateJournal "uninstall" "install-dir-removed" "$dir (prefix kept)"
    else
        rm -rf -- "$dir"
        stateJournal "uninstall" "install-dir-removed" "$dir"
    fi

    summaryAddSystem "removed installation directory: $dir"
}

function uninstallArchiveManifest {
    local archiveDir="$afiStateHome/uninstalled"
    local archiveFile="$archiveDir/$uninstallId.manifest"
    local action
    local index=1

    if ((optDryRun == 1)); then
        logInfo "[dry-run] archive manifest to $archiveFile"
        return 0
    fi

    ensureDir "$archiveDir"
    cp -f -- "$uninstallManifest" "$archiveFile" 2>/dev/null || true

    # Keep what is still pending next to the record itself, so whoever reads the
    # archive later can tell what it still owes.
    if ((${#uninstallPendingUndo[@]} > 0)); then
        {
            printf '\n# not undone by this run: %s\n' "$(date -Iseconds)"
            for action in "${uninstallPendingUndo[@]}"; do
                printf 'pending.%d=%s\n' "$index" "$action"
                index=$((index + 1))
            done
        } >>"$archiveFile"
    fi

    stateJournal "uninstall" "manifest-archived" "$archiveFile"
}

function uninstallConfirm {
    local dir="$1"
    local skipConfirm="${2:-0}"

    ((optDryRun == 1)) && return 0
    ((optYes == 1)) && return 0
    ((skipConfirm == 1)) && return 0

    askYesNo "Remove Autodesk Fusion from $dir?" "no"
}

function uninstallOne {
    local dir="$1"
    local skipConfirm="${2:-0}"

    uninstallLoadManifest "$dir"
    uninstallListUndo

    if ! uninstallConfirm "$dir" "$skipConfirm"; then
        summaryAddNote "Uninstall cancelled: $dir"
        return 1
    fi

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would uninstall $uninstallId from $dir"
        logInfo "[dry-run] prefix: ${uninstallPrefix:-none}"
        if ((${#uninstallUndoEntries[@]} > 0)); then
            for entry in "${uninstallUndoEntries[@]}"; do
                logInfo "[dry-run] undo: ${entry#*=}"
            done
        fi
        return 0
    fi

    uninstallApplyUndo
    uninstallRemoveDesktopEntries
    uninstallRepairMimeHandlers
    uninstallArchiveManifest
    uninstallPendingDetails
    uninstallRemoveInstallDir "$dir"
    stateRegistryRemove "$uninstallId"

    if ((optPurge == 1)) && [[ -n "$afiWorkManifestFile" ]]; then
        rm -f -- "$afiWorkManifestFile"
    fi

    stateJournal "uninstall" "completed" "$uninstallId $dir"
    summaryAddSystem "uninstalled Autodesk Fusion: $dir"
    logSuccess "Autodesk Fusion was removed from $dir"
}

function uninstallAll {
    local entries=()
    local entry
    local id
    local state
    local runtime
    local dir
    local updatedAt

    [[ -s "$afiRegistryFile" ]] \
        || die "No installations found in $afiRegistryFile" "$afiExitError"

    mapfile -t entries < <(grep -v '^$' "$afiRegistryFile")
    ((${#entries[@]} > 0)) \
        || die "No installations found in $afiRegistryFile" "$afiExitError"

    if ((optDryRun == 0 && optYes == 0)); then
        if ! askYesNo "Remove all ${#entries[@]} registered installations?" "no"; then
            summaryAddNote "Uninstall-all cancelled."
            return 0
        fi
    fi

    for entry in "${entries[@]}"; do
        IFS=$'\t' read -r id state runtime dir updatedAt <<<"$entry"
        [[ -n "$id" ]] || continue

        if [[ -d "$dir" ]]; then
            uninstallOne "$dir" 1 || true
        else
            logWarn "Installation directory is missing, removing registry entry: $id"
            stateRegistryRemove "$id"
        fi
    done
}

function uninstallRun {
    if ((optAll == 1)); then
        uninstallAll
        return 0
    fi

    uninstallOne "${optInstallDir:-$afiInstallDir}" 0
}

# shellcheck shell=bash
# shellcheck disable=SC2154
# shellcheck disable=SC2034
#
# State, registry, manifest, journal and the step engine.
#

declare -A afiStepCheckFns=()
declare -A afiStepRunFns=()
declare -A afiStepUndoFns=()
afiRegisteredStepCount=0

function stateRegistryPath {
    printf '%s\n' "$afiRegistryFile"
}

function stateManifestPath {
    printf '%s\n' "$afiInstallManifestDir/manifest"
}

function stateAddNote {
    summaryAddNote "$1"
}

function stateEscapeValue {
    local value="$1"

    value="${value//\\/\\\\}"
    value="${value//$'\t'/\\t}"
    value="${value//$'\n'/\\n}"
    printf '%s' "$value"
}

function stateUnescapeValue {
    local value="$1"
    printf '%b' "$value"
}

function stateSanitize {
    local value="$1"

    value="${value//$'\t'/ }"
    value="${value//$'\n'/ }"
    printf '%s' "$value"
}

# Serialises installer runs. A flock would be simpler, but the lock descriptor is
# inherited by every child process - wineserver keeps it open long after the
# installer exits - so the lock would outlive the run and block the next one.
# A directory with the owner PID disappears with the process, and a leftover
# directory can be recognised as stale by checking whether that PID still lives.
function stateLock {
    local owner=""

    ensureDir "$afiStateHome"

    if mkdir "$afiStateLockDir" 2>/dev/null; then
        :
    else
        owner="$(cat "$afiStateLockDir/pid" 2>/dev/null || true)"
        if [[ -n "$owner" ]] && kill -0 "$owner" 2>/dev/null; then
            die "Another installer run is already active (pid $owner)."                 "$afiExitError"                 "Wait for it to finish or remove the stale lock: $afiStateLockDir"
        fi
        logWarn "Removing a stale installer lock (pid ${owner:-unknown} is gone)."
        rm -rf -- "$afiStateLockDir"
        mkdir "$afiStateLockDir" 2>/dev/null             || die "Cannot create the state lock: $afiStateLockDir" "$afiExitError"
    fi

    printf '%s\n' "$$" >"$afiStateLockDir/pid" 2>/dev/null || true
}

function stateUnlock {
    [[ -n "${afiStateLockDir:-}" && -d "$afiStateLockDir" ]] || return 0
    [[ "$(cat "$afiStateLockDir/pid" 2>/dev/null || true)" == "$$" ]] || return 0
    rm -rf -- "$afiStateLockDir"
}

function stateInit {
    ((optDryRun == 1)) && return 0
    ((afiStateInitialized == 1)) && return 0

    ensureDir "$afiStateHome"
    ensureDir "$afiStateJournalDir"
    stateLock

    afiRunId="$(date +%Y%m%d-%H%M%S)-$$"
    afiCurrentJournal="$afiStateJournalDir/${afiRunId}.journal"
    afiStateInitialized=1
    stateJournal "run" "start" "$commandName"
}

function stateFinish {
    local status="$1"
    local finalState

    ((afiStateInitialized == 1)) || return 0

    if ((status == 130 || status == 143)); then
        finalState="interrupted"
    elif ((status == 0)); then
        if [[ "$commandName" == "install" && -n "$afiInstallId" ]]; then
            finalState="installed"
        else
            finalState="success"
        fi
    else
        finalState="failed"
    fi

    stateJournal "run" "end" "$finalState (exit $status)"

    if [[ "$commandName" == "install" && -n "$afiInstallId" \
        && -f "$afiInstallManifestFile" ]]; then
        stateManifestSet "state" "$finalState"
        stateManifestSet "updatedAt" "$(date -Iseconds)"
        stateRegistryUpsert "$afiInstallId" "$finalState" \
            "${optRuntime:-}" "$afiInstallDir"
        summaryAddArtifact "$afiWorkManifestFile"
    fi
}

function stateStartInstall {
    local existingId
    local existingRuntime
    local existingProton

    ((optDryRun == 1)) && return 0
    ((afiStateInitialized == 1)) || stateInit

    afiInstallManifestFile="$afiInstallManifestDir/manifest"

    if [[ -f "$afiInstallManifestFile" ]]; then
        existingId="$(stateManifestGet id)"
        existingRuntime="$(stateManifestGet runtime)"
        existingProton="$(stateManifestGet protonVersion)"

        if [[ -n "$existingId" \
            && "$existingRuntime" == "${optRuntime:-wine}" \
            && "$existingProton" == "${optProtonVersion:-}" ]]; then
            afiInstallId="$existingId"
            afiWorkManifestFile="$afiManifestDir/${afiInstallId}.manifest"
            ensureDir "$afiManifestDir"
            afiUndoCounter="$(grep -c '^undo\.' "$afiInstallManifestFile" 2>/dev/null || true)"
            stateManifestSet "state" "installing"
            stateManifestSet "updatedAt" "$(date -Iseconds)"
            stateCopyManifest
            stateRegistryUpsert "$afiInstallId" "installing" \
                "${optRuntime:-}" "$afiInstallDir"
            stateJournal "install" "resume" "$afiInstallId $afiInstallDir"
            summaryAddNote "Resuming install ID: $afiInstallId"
            return 0
        fi
    fi

    afiInstallId="$(date +%Y%m%d-%H%M%S)-$$"
    afiUndoCounter=0
    afiWorkManifestFile="$afiManifestDir/${afiInstallId}.manifest"

    ensureDir "$afiInstallManifestDir"
    ensureDir "$afiManifestDir"

    stateManifestInit
    stateRegistryUpsert "$afiInstallId" "installing" \
        "${optRuntime:-}" "$afiInstallDir"
    stateJournal "install" "start" "$afiInstallId $afiInstallDir"
    summaryAddNote "Install ID: $afiInstallId"
}

function stateManifestInit {
    local tmp="$afiInstallManifestFile.tmp.$$"

    ((optDryRun == 1)) && return 0
    [[ -n "$afiInstallManifestFile" ]] || return 0

    ensureDir "$(dirname -- "$afiInstallManifestFile")"

    {
        printf 'schema=%s\n' "$afiSchemaVersion"
        printf 'id=%s\n' "$(stateEscapeValue "$afiInstallId")"
        printf 'scriptVersion=%s\n' "$(stateEscapeValue "$afiVersion")"
        printf 'createdAt=%s\n' "$(date -Iseconds)"
        printf 'updatedAt=%s\n' "$(date -Iseconds)"
        printf 'state=installing\n'
        printf 'command=install\n'
        printf 'installDir=%s\n' "$(stateEscapeValue "$afiInstallDir")"
        printf 'workDir=%s\n' "$(stateEscapeValue "$afiWorkDir")"
        printf 'runtime=%s\n' "$(stateEscapeValue "${optRuntime:-}")"
        printf 'protonVersion=%s\n' "$(stateEscapeValue "${optProtonVersion:-}")"
        printf 'prefix=\n'
    } >"$tmp"

    mv -f -- "$tmp" "$afiInstallManifestFile"
    stateCopyManifest
    afiManifestInitialized=1
}

function stateCopyManifest {
    [[ -n "$afiInstallManifestFile" && -n "$afiWorkManifestFile" ]] || return 0
    [[ -f "$afiInstallManifestFile" ]] || return 0
    ((optDryRun == 1)) && return 0

    ensureDir "$(dirname -- "$afiWorkManifestFile")"
    cp -f -- "$afiInstallManifestFile" "$afiWorkManifestFile" 2>/dev/null || true
}

function stateManifestSet {
    local key="$1"
    local value="$2"
    local file="${3:-$afiInstallManifestFile}"
    local tmp

    ((optDryRun == 1)) && return 0
    [[ -n "$file" && -n "$key" ]] || return 0

    ensureDir "$(dirname -- "$file")"
    tmp="$file.tmp.$$"

    if [[ -f "$file" ]]; then
        awk -v prefix="${key}=" 'index($0, prefix) != 1' "$file" >"$tmp" \
            || return 1
    else
        : >"$tmp"
    fi

    printf '%s=%s\n' "$key" "$(stateEscapeValue "$value")" >>"$tmp"
    mv -f -- "$tmp" "$file"

    if [[ "$file" == "$afiInstallManifestFile" ]]; then
        stateCopyManifest
    fi
}

function stateManifestGet {
    local key="$1"
    local file="${2:-$afiInstallManifestFile}"
    local encoded

    [[ -f "$file" ]] || return 0
    encoded="$(awk -v prefix="${key}=" \
        'index($0, prefix) == 1 { print substr($0, length(prefix) + 1); exit }' \
        "$file")"
    stateUnescapeValue "$encoded"
}

function stateRegistryUpsert {
    local id="$1"
    local state="$2"
    local runtime="${3:-}"
    local installDir="${4:-}"
    local tmp

    ((optDryRun == 1)) && return 0
    [[ -n "$id" ]] || return 0

    ensureDir "$(dirname -- "$afiRegistryFile")"
    tmp="$afiRegistryFile.tmp.$$"

    if [[ -f "$afiRegistryFile" ]]; then
        awk -F '\t' -v id="$id" '$1 != id' "$afiRegistryFile" >"$tmp" \
            || return 1
    else
        : >"$tmp"
    fi

    printf '%s\t%s\t%s\t%s\t%s\n' \
        "$(stateSanitize "$id")" \
        "$(stateSanitize "$state")" \
        "$(stateSanitize "$runtime")" \
        "$(stateSanitize "$installDir")" \
        "$(date -Iseconds)" >>"$tmp"
    mv -f -- "$tmp" "$afiRegistryFile"
}

function stateRegistryRemove {
    local id="$1"
    local tmp

    ((optDryRun == 1)) && return 0
    [[ -n "$id" && -f "$afiRegistryFile" ]] || return 0

    tmp="$afiRegistryFile.tmp.$$"
    awk -F '\t' -v id="$id" '$1 != id' "$afiRegistryFile" >"$tmp" \
        || return 1
    mv -f -- "$tmp" "$afiRegistryFile"
}

function stateJournal {
    local category="$1"
    local action="$2"
    local detail="${3-}"

    ((optDryRun == 1)) && return 0
    [[ -n "$afiCurrentJournal" ]] || return 0

    ensureDir "$(dirname -- "$afiCurrentJournal")"
    printf '%s\t%s\t%s\t%s\t%s\n' \
        "$(date -Iseconds)" \
        "$(stateSanitize "${afiInstallId:-$afiRunId}")" \
        "$(stateSanitize "$category")" \
        "$(stateSanitize "$action")" \
        "$(stateSanitize "$detail")" >>"$afiCurrentJournal"
}

function stateRecordFile {
    local action="$1"
    local path="$2"
    local hash=""

    summaryAddFile "$action" "$path"
    stateJournal "file" "$action" "$path"

    if [[ -n "$afiInstallManifestFile" ]]; then
        if [[ "$action" != "removed" && -f "$path" ]]; then
            hash="$(sha256sum -- "$path" 2>/dev/null | awk '{ print $1 }')"
        fi
        stateManifestSet "file.$path" "$action|${hash:-}"
    fi
}

function stateRecordPackage {
    local action="$1"
    local name="$2"

    summaryAddPackage "$action" "$name"
    stateJournal "package" "$action" "$name"

    if [[ -n "$afiInstallManifestFile" ]]; then
        stateManifestSet "pkg.$name" "$action"
    fi
}

function stateRecordSystem {
    local key="$1"
    local detail="$2"

    summaryAddSystem "$key: $detail"
    stateJournal "system" "$key" "$detail"

    if [[ -n "$afiInstallManifestFile" ]]; then
        stateManifestSet "system.$key" "$detail"
    fi
}

function stateRecordArtifact {
    local path="$1"

    summaryAddArtifact "$path"
    stateJournal "artifact" "created" "$path"

    if [[ -n "$afiInstallManifestFile" ]]; then
        stateManifestSet "artifact.$path" "created"
    fi
}

function stateStepIsDone {
    local name="$1"
    [[ "$(stateManifestGet "step.$name")" == done* ]]
}

function stateStepSet {
    local name="$1"
    local status="$2"
    stateManifestSet "step.$name" "$status|$(date -Iseconds)"
}

function stateAddUndo {
    local entry="$1"

    [[ -n "$entry" ]] || return 0
    afiUndoCounter=$((afiUndoCounter + 1))
    stateJournal "undo" "$afiUndoCounter" "$entry"

    if [[ -n "$afiInstallManifestFile" ]]; then
        stateManifestSet "undo.$afiUndoCounter" "$entry"
    fi
}

function stepRegister {
    local name="$1"
    local checkFn="${2-}"
    local runFn="${3-}"
    local undoFn="${4-}"

    if [[ -z "$name" || -z "$runFn" ]]; then
        die "stepRegister requires a name and a run function." "$afiExitError"
    fi

    afiStepCheckFns["$name"]="$checkFn"
    afiStepRunFns["$name"]="$runFn"
    afiStepUndoFns["$name"]="$undoFn"
    afiRegisteredStepCount=$((afiRegisteredStepCount + 1))
}

function stepRun {
    local name="$1"
    local checkFn="${afiStepCheckFns[$name]-}"
    local runFn="${afiStepRunFns[$name]-}"

    if [[ -z "$runFn" ]]; then
        die "Unknown step: $name" "$afiExitError"
    fi

    if stateStepIsDone "$name"; then
        if [[ -z "$checkFn" ]] || "$checkFn"; then
            stepBegin "$afiRegisteredStepCount" "$name"
            stepEnd "skip"
            stateJournal "step" "$name" "skipped"
            return 0
        fi
    fi

    stepBegin "$afiRegisteredStepCount" "$name"
    stateJournal "step" "$name" "running"

    if "$runFn"; then
        stateStepSet "$name" "done"
        stateJournal "step" "$name" "done"
        stepEnd "ok"
    else
        stateStepSet "$name" "failed"
        stateJournal "step" "$name" "failed"
        stepEnd "fail"
        die "Step failed: $name" "$afiExitError"
    fi
}

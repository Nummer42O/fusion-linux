# shellcheck shell=bash
# shellcheck disable=SC2154
#
# show-changes: render what an installation recorded, grouped and readable.
# Read-only - it never writes to the manifest, the journal or the system.

changesStepDescription() {
    case "$1" in
        dependencies) printf 'apt package groups (runtime, Wine build)' ;;
        downloads)    printf 'Fusion installer, WebView2, winetricks, icon and helper files' ;;
        python)       printf 'CPython for umu-launcher (system python when new enough)' ;;
        umu)          printf 'umu-launcher bundle and Steam Runtime' ;;
        prefix)       printf 'Wine prefix creation and reuse' ;;
        winetricks)   printf 'winetricks groups (.NET, fonts, msxml, components)' ;;
        dxvk)         printf 'DXVK in the prefix (QtWebEngine panels)' ;;
        overrides)    printf 'DLL overrides and Wine desktop integration' ;;
        idm)          printf 'vendor Identity Manager package' ;;
        client)       printf 'Fusion client through the webdeploy streamer' ;;
        extensions)   printf 'requested Fusion extensions' ;;
        desktop)      printf 'launcher, desktop entries and MIME handler' ;;
        *)            printf '' ;;
    esac
}

# Fills the m_* arrays of the caller (dynamic scope) from one manifest.
changesReadManifest() {
    local manifest="$1"
    local line key value

    while IFS= read -r line; do
        [[ "$line" == *=* ]] || continue
        key="${line%%=*}"
        value="$(stateUnescapeValue "${line#*=}")"

        case "$key" in
            id)          m_id="$value" ;;
            runtime)     m_runtime="$value" ;;
            installDir)  m_installDir="$value" ;;
            prefix)      m_prefix="$value" ;;
            schema)      m_schema="$value" ;;
            createdAt)   m_createdAt="$value" ;;
            file.*)
                m_files+=("${value%%|*}"$'\t'"${key#file.}"$'\t'"${value#*|}")
                ;;
            artifact.*)
                m_artifacts+=("${key#artifact.}")
                ;;
            pkg.*)
                m_packages+=("$value"$'\t'"${key#pkg.}")
                ;;
            system.*)
                m_system+=("${key#system.}"$'\t'"$value")
                ;;
            step.*)
                m_steps+=("${key#step.}"$'\t'"${value%%|*}"$'\t'"${value#*|}")
                ;;
            undo.*)
                m_undo+=("${key#undo.}"$'\t'"$value")
                ;;
            pending.*)
                m_pending+=("${key#pending.}"$'\t'"$value")
                ;;
        esac
    done <"$manifest"
}

# Merges every journal that belongs to this installation, oldest first, and
# records the history of each entry (and the step that produced it).
changesLoadJournal() {
    local id="$1"
    local journal file="$m_journalFile"
    local ts category action detail
    local step=""

    : >"$file"
    for journal in "$afiStateJournalDir"/*.journal; do
        [[ -f "$journal" ]] || continue
        awk -F'\t' -v id="$id" '$2 == id' "$journal" >>"$file" 2>/dev/null || true
    done

    [[ -s "$file" ]] || return 0
    sort -s -t$'\t' -k1,1 "$file" -o "$file"
    m_journalOk=1

    while IFS=$'\t' read -r ts _ category action detail; do
        case "$category" in
            step)
                step="$action"
                ;;
            file)
                m_histFile["$detail"]+="$ts"$'\t'"$step"$'\t'"$action"$'\n'
                ;;
            artifact)
                m_histArtifact["$detail"]+="$ts"$'\t'"$step"$'\t'"$action"$'\n'
                ;;
            package)
                m_histPackage["$detail"]+="$ts"$'\t'"$step"$'\t'"$action"$'\n'
                ;;
            system)
                m_histSystem["$action"]+="$ts"$'\t'"$step"$'\t'"$detail"$'\n'
                ;;
        esac
    done <"$file"
}

changesFileDrift() {
    local action="$1" path="$2" hash="$3"
    local actual

    [[ "$action" == "removed" ]] && return 0
    [[ -n "$hash" ]] || return 0
    if [[ ! -e "$path" ]]; then
        printf 'missing'
        return 0
    fi
    actual="$(sha256sum -- "$path" 2>/dev/null | awk '{ print $1 }')"
    if [[ "$actual" == "$hash" ]]; then
        printf 'ok'
    else
        printf 'changed'
    fi
}

changesArtifactStatus() {
    if [[ -e "$1" ]]; then
        printf 'present'
    else
        printf 'missing'
    fi
}


changesAddLine() {
    m_lines+=("$1")
}

changesAddGroup() {
    ((${#m_lines[@]} == 0)) || m_lines+=("")
    m_lines+=("$1")
}

changesFormatStamp() {
    local iso="$1"

    if ((optVerbose == 1)); then
        printf '%s' "$iso"
        return 0
    fi
    if ((${#iso} >= 16)); then
        printf '%s %s' "${iso:0:10}" "${iso:11:5}"
        return 0
    fi
    printf '%s' "$iso"
}

changesAddHistory() {
    local history="${1-}"
    local at step action

    [[ -n "$history" ]] || return 0
    while IFS=$'\t' read -r at step action; do
        [[ -n "$at" ]] || continue
        printf -v line '      %-9s  %s  %s' "$action" \
            "$(changesFormatStamp "$at")" "${step:-unknown step}"
        m_lines+=("$line")
    done <<<"$history"
}

changesEmitText() {
    local name status at description line
    local padName=0 padKey=0
    local -a sortedSteps=() sortedFiles=() sortedArtifacts=() sortedPackages=()
    local -a sortedSystem=() sortedUndo=() sortedPending=()
    local action fileAction pkgAction path hash entry marker
    local createdCount=0 modifiedCount=0 removedCount=0
    local installedCount=0 removedPkgCount=0
    local lastChange=""
    local printedHeader

    if ((${#m_steps[@]} > 0)); then
        mapfile -t sortedSteps < <(printf '%s\n' "${m_steps[@]}" | sort -t$'\t' -k3,3)
    fi
    if ((${#m_files[@]} > 0)); then
        mapfile -t sortedFiles < <(printf '%s\n' "${m_files[@]}" | sort -t$'\t' -k1,1 -k2,2)
    fi
    if ((${#m_artifacts[@]} > 0)); then
        mapfile -t sortedArtifacts < <(printf '%s\n' "${m_artifacts[@]}" | sort)
    fi
    if ((${#m_packages[@]} > 0)); then
        mapfile -t sortedPackages < <(printf '%s\n' "${m_packages[@]}" | sort -t$'\t' -k1,1 -k2,2)
    fi
    if ((${#m_system[@]} > 0)); then
        mapfile -t sortedSystem < <(printf '%s\n' "${m_system[@]}" | sort -t$'\t' -k1,1)
    fi
    if ((${#m_undo[@]} > 0)); then
        mapfile -t sortedUndo < <(printf '%s\n' "${m_undo[@]}" | sort -t$'\t' -k1,1n)
    fi
    if ((${#m_pending[@]} > 0)); then
        mapfile -t sortedPending < <(printf '%s\n' "${m_pending[@]}" | sort -t$'\t' -k1,1n)
    fi

    for entry in "${sortedSteps[@]:-}"; do
        [[ -n "$entry" ]] || continue
        IFS=$'\t' read -r name status at <<<"$entry"
        if ((${#name} > padName)); then
            padName=${#name}
        fi
        if [[ -z "$lastChange" || "$at" > "$lastChange" ]]; then
            lastChange="$at"
        fi
    done

    changesAddLine "$m_id · $m_runtime · $m_installDir"
    line="created $(changesFormatStamp "$m_createdAt")"
    [[ -z "$lastChange" ]] || line+=" · last change $(changesFormatStamp "$lastChange")"
    [[ -z "$m_schema" ]] || line+=" · schema $m_schema"
    changesAddLine "$line"
    if ((optVerbose == 1)) && [[ -n "$m_prefix" ]]; then
        changesAddLine "wine prefix $m_prefix"
    fi

    changesAddGroup "Steps (${#sortedSteps[@]})"
    if ((${#sortedSteps[@]} == 0)); then
        changesAddLine "  (none)"
    fi
    for entry in "${sortedSteps[@]:-}"; do
        [[ -n "$entry" ]] || continue
        IFS=$'\t' read -r name status at <<<"$entry"
        description="$(changesStepDescription "$name")"
        printf -v line '  %-*s  %-5s  %-16s  %s' "$padName" "$name" "$status" \
            "$(changesFormatStamp "$at")" "$description"
        changesAddLine "$line"
    done


    for entry in "${sortedFiles[@]:-}"; do
        [[ -n "$entry" ]] || continue
        action="${entry%%$'\t'*}"
        case "$action" in
            created)  createdCount=$((createdCount + 1)) ;;
            modified) modifiedCount=$((modifiedCount + 1)) ;;
            removed)  removedCount=$((removedCount + 1)) ;;
        esac
    done
    line="Files (${#sortedFiles[@]}"
    if ((${#sortedFiles[@]} > 0)); then
        line+=" —"
        ((createdCount == 0)) || line+=" $createdCount created,"
        ((modifiedCount == 0)) || line+=" $modifiedCount modified,"
        ((removedCount == 0)) || line+=" $removedCount removed,"
        line="${line%,}"
    fi
    line+=")"
    changesAddGroup "$line"
    if ((${#sortedFiles[@]} == 0)); then
        changesAddLine "  (none)"
    fi
    for action in created modified removed; do
        printedHeader=0
        for entry in "${sortedFiles[@]:-}"; do
            [[ -n "$entry" ]] || continue
            IFS=$'\t' read -r fileAction path hash <<<"$entry"
            [[ "$fileAction" == "$action" ]] || continue
            if ((printedHeader == 0)); then
                changesAddLine "  $action"
                printedHeader=1
            fi
            line="    $path"
            if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
                marker="$(changesFileDrift "$action" "$path" "$hash")"
                [[ -z "$marker" ]] || line="    [$marker] $path"
            fi
            if ((optVerbose == 1)) && [[ -n "$hash" ]]; then
                line+="  $hash"
            fi
            changesAddLine "$line"
            if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
                changesAddHistory "${m_histFile[$path]:-}"
            fi
        done
    done

    changesAddGroup "Artifacts (${#sortedArtifacts[@]})"
    if ((${#sortedArtifacts[@]} == 0)); then
        changesAddLine "  (none)"
    fi
    for entry in "${sortedArtifacts[@]:-}"; do
        [[ -n "$entry" ]] || continue
        if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
            changesAddLine "  [$(changesArtifactStatus "$entry")] $entry"
            changesAddHistory "${m_histArtifact[$entry]:-}"
            continue
        fi
        changesAddLine "  $entry"
    done

    for entry in "${sortedPackages[@]:-}"; do
        [[ -n "$entry" ]] || continue
        action="${entry%%$'\t'*}"
        if [[ "$action" == "installed" ]]; then
            installedCount=$((installedCount + 1))
        else
            removedPkgCount=$((removedPkgCount + 1))
        fi
    done
    line="Packages (${#sortedPackages[@]}"
    if ((${#sortedPackages[@]} > 0)); then
        line+=" —"
        ((installedCount == 0)) || line+=" $installedCount installed,"
        ((removedPkgCount == 0)) || line+=" $removedPkgCount removed,"
        line="${line%,}"
    fi
    line+=")"
    changesAddGroup "$line"
    if ((${#sortedPackages[@]} == 0)); then
        changesAddLine "  (none)"
    fi
    for action in installed removed; do
        printedHeader=0
        for entry in "${sortedPackages[@]:-}"; do
            [[ -n "$entry" ]] || continue
            IFS=$'\t' read -r pkgAction name <<<"$entry"
            [[ "$pkgAction" == "$action" ]] || continue
            if ((printedHeader == 0)); then
                changesAddLine "  $action"
                printedHeader=1
            fi
            changesAddLine "    $name"
            if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
                changesAddHistory "${m_histPackage[$name]:-}"
            fi
        done
    done

    for entry in "${sortedSystem[@]:-}"; do
        [[ -n "$entry" ]] || continue
        key="${entry%%$'\t'*}"
        if ((${#key} > padKey)); then
            padKey=${#key}
        fi
    done
    changesAddGroup "System changes (${#sortedSystem[@]})"
    if ((${#sortedSystem[@]} == 0)); then
        changesAddLine "  (none)"
    fi
    for entry in "${sortedSystem[@]:-}"; do
        [[ -n "$entry" ]] || continue
        IFS=$'\t' read -r key value <<<"$entry"
        printf -v line '  %-*s  %s' "$padKey" "$key" "$value"
        changesAddLine "$line"
        if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
            changesAddHistory "${m_histSystem[$key]:-}"
        fi
    done

    changesAddGroup "Undo actions (${#sortedUndo[@]})"
    if ((${#sortedUndo[@]} == 0)); then
        changesAddLine "  (none)"
    fi
    for entry in "${sortedUndo[@]:-}"; do
        [[ -n "$entry" ]] || continue
        IFS=$'\t' read -r name value <<<"$entry"
        changesAddLine "  $name  ${value//|/  }"
    done

    if ((${#sortedPending[@]} > 0)); then
        changesAddGroup "Pending actions (${#sortedPending[@]})"
        for entry in "${sortedPending[@]:-}"; do
            [[ -n "$entry" ]] || continue
            IFS=$'\t' read -r name value <<<"$entry"
            changesAddLine "  $name  $value"
        done
    fi

    if ((optWithJournal == 1)) && ((m_journalOk == 0)); then
        changesAddLine ""
        changesAddLine "No journal available for this installation; history is omitted."
    fi
}

changesJsonHistory() {
    local history="${1-}"
    local at step action separator=""

    if [[ -z "$history" ]]; then
        printf '[]'
        return 0
    fi
    printf '['
    while IFS=$'\t' read -r at step action; do
        [[ -n "$at" ]] || continue
        printf '%s{"at":"%s","step":"%s","action":"%s"}' \
            "$separator" "$(jsonEscape "$at")" "$(jsonEscape "$step")" \
            "$(jsonEscape "$action")"
        separator=","
    done <<<"$history"
    printf ']'
}

changesJsonStringArray() {
    local item separator=""

    if (($# == 0)); then
        printf '[]'
        return 0
    fi
    printf '['
    for item in "$@"; do
        printf '%s"%s"' "$separator" "$(jsonEscape "$item")"
        separator=","
    done
    printf ']'
}

changesEmitJson() {
    local id="$1"
    local entry name status at description key value action fileAction pkgAction
    local path hash lastChange="" sep drift
    local -a filtered=()

    for entry in "${m_steps[@]:-}"; do
        [[ -n "$entry" ]] || continue
        IFS=$'\t' read -r name status at <<<"$entry"
        if [[ -z "$lastChange" || "$at" > "$lastChange" ]]; then
            lastChange="$at"
        fi
    done

    printf '{"id":"%s","runtime":"%s","installDir":"%s","prefix":"%s",' \
        "$(jsonEscape "$id")" "$(jsonEscape "$m_runtime")" \
        "$(jsonEscape "$m_installDir")" "$(jsonEscape "$m_prefix")"
    printf '"schema":"%s","createdAt":"%s","lastChange":"%s",' \
        "$(jsonEscape "$m_schema")" "$(jsonEscape "$m_createdAt")" \
        "$(jsonEscape "$lastChange")"

    printf '"steps":['
    sep=""
    for entry in "${m_steps[@]:-}"; do
        [[ -n "$entry" ]] || continue
        IFS=$'\t' read -r name status at <<<"$entry"
        printf '%s{"name":"%s","status":"%s","at":"%s","description":"%s"}' \
            "$sep" "$(jsonEscape "$name")" "$(jsonEscape "$status")" \
            "$(jsonEscape "$at")" "$(jsonEscape "$(changesStepDescription "$name")")"
        sep=","
    done
    printf '],'

    printf '"files":{'
    sep=""
    for action in created modified removed; do
        printf '%s"%s":[' "$sep" "$action"
        sep=","
        local inner=""
        for entry in "${m_files[@]:-}"; do
            [[ -n "$entry" ]] || continue
            IFS=$'\t' read -r fileAction path hash <<<"$entry"
            [[ "$fileAction" == "$action" ]] || continue
            printf '%s{"path":"%s","hash":"%s"' "$inner" \
                "$(jsonEscape "$path")" "$(jsonEscape "$hash")"
            inner=","
            if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
                drift="$(changesFileDrift "$action" "$path" "$hash")"
                [[ -z "$drift" ]] || printf ',"drift":"%s"' "$(jsonEscape "$drift")"
                printf ',"history":'
                changesJsonHistory "${m_histFile[$path]:-}"
            fi
            printf '}'
        done
        printf ']'
    done
    printf '},'

    printf '"artifacts":['
    sep=""
    for entry in "${m_artifacts[@]:-}"; do
        [[ -n "$entry" ]] || continue
        printf '%s{"path":"%s"' "$sep" "$(jsonEscape "$entry")"
        sep=","
        if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
            printf ',"status":"%s","history":' "$(changesArtifactStatus "$entry")"
            changesJsonHistory "${m_histArtifact[$entry]:-}"
        fi
        printf '}'
    done
    printf '],'

    printf '"packages":{'
    sep=""
    for action in installed removed; do
        printf '%s"%s":[' "$sep" "$action"
        sep=","
        local innerPkg=""
        for entry in "${m_packages[@]:-}"; do
            [[ -n "$entry" ]] || continue
            IFS=$'\t' read -r pkgAction name <<<"$entry"
            [[ "$pkgAction" == "$action" ]] || continue
            printf '%s{"name":"%s"' "$innerPkg" "$(jsonEscape "$name")"
            innerPkg=","
            if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
                printf ',"history":'
                changesJsonHistory "${m_histPackage[$name]:-}"
            fi
            printf '}'
        done
        printf ']'
    done
    printf '},'

    printf '"system":['
    sep=""
    for entry in "${m_system[@]:-}"; do
        [[ -n "$entry" ]] || continue
        IFS=$'\t' read -r key value <<<"$entry"
        printf '%s{"key":"%s","value":"%s"' "$sep" \
            "$(jsonEscape "$key")" "$(jsonEscape "$value")"
        sep=","
        if ((optWithJournal == 1)) && ((m_journalOk == 1)); then
            printf ',"history":'
            changesJsonHistory "${m_histSystem[$key]:-}"
        fi
        printf '}'
    done
    printf '],'

    printf '"undo":['
    sep=""
    for entry in "${m_undo[@]:-}"; do
        [[ -n "$entry" ]] || continue
        IFS=$'\t' read -r name value <<<"$entry"
        printf '%s{"index":"%s","action":"%s","detail":"%s"}' "$sep" \
            "$(jsonEscape "$name")" "$(jsonEscape "${value%%|*}")" \
            "$(jsonEscape "${value#*|}")"
        sep=","
    done
    printf '],'

    filtered=()
    if ((optWithJournal == 1)) && ((m_journalOk == 0)); then
        filtered+=("no journal available for this installation; history is omitted")
    fi
    printf '"warnings":'
    changesJsonStringArray "${filtered[@]}"
    printf '}'
}

changesPage() {
    local file="$1"
    local rows="" lineCount="" threshold=0
    local -a pager=(less -R)

    if ((optDisablePager == 1)) || [[ ! -t 1 ]]; then
        cat -- "$file"
        return 0
    fi

    lineCount="$(wc -l <"$file")"
    rows="$(tput lines 2>/dev/null || true)"
    if [[ "$rows" =~ ^[0-9]+$ ]] && ((rows > 0)); then
        threshold=$((rows * 2))
    else
        threshold=50
    fi
    if ((lineCount <= threshold)); then
        cat -- "$file"
        return 0
    fi

    if [[ -n "${PAGER:-}" ]]; then
        read -r -a pager <<<"$PAGER"
    fi
    if ! command -v "${pager[0]}" >/dev/null 2>&1; then
        cat -- "$file"
        return 0
    fi
    "${pager[@]}" <"$file" || cat -- "$file"
}

changesRun() {
    local -a targets=()
    local -a outLines=()
    local -a m_files=() m_artifacts=() m_packages=() m_system=()
    local -a m_steps=() m_undo=() m_pending=() m_lines=()
    local -A m_histFile=() m_histArtifact=() m_histPackage=() m_histSystem=()
    local manifest dir tmpFile
    local m_id="" m_runtime="" m_installDir="" m_prefix="" m_schema="" m_createdAt=""
    local m_journalOk=0 m_journalFile=""
    local rendered=0
    local first=1

    if ((optAll == 1)); then
        if [[ ! -s "$afiRegistryFile" ]]; then
            die "No installations found in $afiRegistryFile" "$afiExitError"
        fi
        while IFS=$'\t' read -r _ _ _ dir _; do
            [[ -n "$dir" ]] || continue
            targets+=("$dir")
        done < <(grep -v '^$' "$afiRegistryFile" || true)
        ((${#targets[@]} > 0)) \
            || die "No installations found in $afiRegistryFile" "$afiExitError"
    else
        targets=("$afiInstallDir")
    fi

    if ((optJson == 1)); then
        printf '{"installations":['
    fi

    for dir in "${targets[@]}"; do
        manifest="$dir/.installer/manifest"
        if [[ ! -f "$manifest" ]]; then
            logWarn "No manifest in $dir; skipping."
            continue
        fi

        m_id=""
        m_runtime=""
        m_installDir="$dir"
        m_prefix=""
        m_schema=""
        m_createdAt=""
        m_files=()
        m_artifacts=()
        m_packages=()
        m_system=()
        m_steps=()
        m_undo=()
        m_pending=()
        m_histFile=()
        m_histArtifact=()
        m_histPackage=()
        m_histSystem=()
        m_journalOk=0
        m_journalFile=""
        m_lines=()

        changesReadManifest "$manifest"

        if ((optWithJournal == 1)); then
            m_journalFile="$(mktemp 2>/dev/null || printf '%s' "${TMPDIR:-/tmp}/afi-changes.$$")"
            changesLoadJournal "${m_id:-}"
            if [[ -f "$m_journalFile" ]]; then
                rm -f -- "$m_journalFile"
            fi
            if ((m_journalOk == 0)); then
                logWarn "No journal for installation ${m_id:-$dir}; history is omitted."
            fi
        fi

        if ((optJson == 1)); then
            if ((first == 0)); then
                printf ','
            fi
            first=0
            changesEmitJson "${m_id:-unknown}"
            rendered=$((rendered + 1))
            continue
        fi

        changesEmitText
        if ((${#outLines[@]} > 0)); then
            outLines+=("")
        fi
        outLines+=("${m_lines[@]}")
        rendered=$((rendered + 1))
    done

    if ((optJson == 1)); then
        printf ']}\n'
        if ((rendered == 0)); then
            return "$afiExitError"
        fi
        return 0
    fi

    if ((rendered == 0)); then
        return "$afiExitError"
    fi

    tmpFile="$(mktemp 2>/dev/null || printf '%s' "${TMPDIR:-/tmp}/afi-changes-out.$$")"
    printf '%s\n' "${outLines[@]}" >"$tmpFile"
    changesPage "$tmpFile"
    rm -f -- "$tmpFile"
}



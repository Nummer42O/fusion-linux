# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Package plans and system package resolution.
# The actual apt implementation follows in Phase 2.
#

afiPackagePlanGroups=()
afiPackagePlanEntries=()

function packagePlanReset {
    afiPackagePlanGroups=()
    afiPackagePlanEntries=()
}

function packagePlanAdd {
    local group="$1"
    local package="$2"
    local reason="${3-}"
    local existing

    [[ -n "$group" && -n "$package" ]] || return 0

    for existing in "${afiPackagePlanGroups[@]}"; do
        [[ "$existing" == "$group" ]] && {
            afiPackagePlanEntries+=("$group|$package|$reason")
            return 0
        }
    done

    afiPackagePlanGroups+=("$group")
    afiPackagePlanEntries+=("$group|$package|$reason")
}

function packagePlanIsInstalled {
    dpkg-query -W -f='${Status}' "$1" 2>/dev/null \
        | grep -q 'install ok installed'
}

function packagePlanCount {
    local group="$1"
    local entry
    local count=0

    for entry in "${afiPackagePlanEntries[@]}"; do
        [[ "${entry%%|*}" == "$group" ]] && count=$((count + 1))
    done
    printf '%s' "$count"
}

function packagePlanPrint {
    local group="$1"
    local entry
    local entryGroup
    local package
    local reason
    local status

    printf 'Package plan: %s\n' "$group"

    for entry in "${afiPackagePlanEntries[@]}"; do
        IFS='|' read -r entryGroup package reason <<<"$entry"
        [[ "$entryGroup" == "$group" ]] || continue

        status="new"
        if packagePlanIsInstalled "$package"; then
            status="installed"
        fi

        if [[ -n "$reason" ]]; then
            printf '  [%s] %s - %s\n' "$status" "$package" "$reason"
        else
            printf '  [%s] %s\n' "$status" "$package"
        fi
    done
}

function packagePlanConfirm {
    local group="$1"
    local prompt="${2:-Install these packages?}"
    local count

    count="$(packagePlanCount "$group")"
    ((count > 0)) || return 0

    packagePlanPrint "$group"

    if ((optYes == 1)); then
        logDebug "Auto-confirmed package group: $group"
        return 0
    fi

    if askYesNo "$prompt" "no"; then
        return 0
    fi

    summaryAddNote "Declined package group: $group"
    return 1
}

function depsRun {
    notImplemented "Dependency resolution" "Phase 2"
}

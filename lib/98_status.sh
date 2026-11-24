# shellcheck shell=bash
#
# Status and clean commands. Status is available from Phase 0; clean follows in Phase 6.
#

status_run() {
    local installed="no"
    local manifest="no"
    local registry="no"
    local warning
    local warnings_json=""
    local separator=""

    [[ -d "$AFI_INSTALL_DIR" ]] && installed="yes"
    [[ -f "$AFI_REGISTRY_FILE" ]] && registry="yes"
    [[ -f "$AFI_INSTALL_MANIFEST_DIR/manifest" ]] && manifest="yes"

    if ((${#AFI_SUMMARY_WARNINGS[@]} > 0)); then
        for warning in "${AFI_SUMMARY_WARNINGS[@]}"; do
            warnings_json+="${separator}\"$(json_escape "$warning")\""
            separator=","
        done
    fi

    if ((OPT_JSON == 1)); then
        printf '{'
        printf '"version":"%s",' "$(json_escape "$AFI_VERSION")"
        printf '"command":"status",'
        printf '"platform":"%s",' "$(json_escape "$PLATFORM_NAME")"
        printf '"support":"%s",' "$(json_escape "$PLATFORM_SUPPORT_LABEL")"
        printf '"apt_available":%s,' "$([[ $PLATFORM_APT_AVAILABLE -eq 1 ]] && echo true || echo false)"
        printf '"work_dir":"%s",' "$(json_escape "$AFI_WORK_DIR")"
        printf '"install_dir":"%s",' "$(json_escape "$AFI_INSTALL_DIR")"
        printf '"install_dir_present":%s,' "$([[ $installed == yes ]] && echo true || echo false)"
        printf '"runtime_dir":"%s",' "$(json_escape "$AFI_RUNTIME_DIR")"
        printf '"state_dir":"%s",' "$(json_escape "$AFI_STATE_HOME")"
        printf '"registry":"%s",' "$(json_escape "$AFI_REGISTRY_FILE")"
        printf '"registry_present":%s,' "$([[ $registry == yes ]] && echo true || echo false)"
        printf '"manifest":"%s",' "$(json_escape "$AFI_INSTALL_MANIFEST_DIR/manifest")"
        printf '"manifest_present":%s,' "$([[ $manifest == yes ]] && echo true || echo false)"
        printf '"warnings":[%s]' "$warnings_json"
        printf '}\n'
        return 0
    fi

    printf '%s %s\n' "$AFI_NAME" "$AFI_VERSION"
    printf 'Platform: %s (%s)\n' "$PLATFORM_NAME" "$PLATFORM_SUPPORT_LABEL"
    printf 'APT available: %s\n' "$([[ $PLATFORM_APT_AVAILABLE -eq 1 ]] && printf 'yes' || printf 'no')"
    printf 'Work directory: %s\n' "$AFI_WORK_DIR"
    printf 'Install directory: %s (%s)\n' \
        "$AFI_INSTALL_DIR" "$([[ $installed == yes ]] && printf 'present' || printf 'not present')"
    printf 'Runtime directory: %s\n' "$AFI_RUNTIME_DIR"
    printf 'State directory: %s\n' "$AFI_STATE_HOME"
    printf 'Registry: %s (%s)\n' \
        "$AFI_REGISTRY_FILE" "$([[ $registry == yes ]] && printf 'present' || printf 'not initialized')"
    printf 'Manifest: %s (%s)\n' \
        "$AFI_INSTALL_MANIFEST_DIR/manifest" "$([[ $manifest == yes ]] && printf 'present' || printf 'not present')"

    if ((${#AFI_SUMMARY_WARNINGS[@]} > 0)); then
        printf 'Warnings:\n'
        for warning in "${AFI_SUMMARY_WARNINGS[@]}"; do
            printf '  - %s\n' "$warning"
        done
    fi
}

clean_run() {
    not_implemented "Cleaning work artifacts" "Phase 6"
}

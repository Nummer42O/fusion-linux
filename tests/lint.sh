#!/usr/bin/env bash
#
# Static checks for the installer: bash -n and shellcheck, one file at a time.
#
# The linter runs per file on purpose. With `-x` (follow sourced files),
# version 0.8 never finishes on tests/smoke.sh: that file sources the large
# lib modules dozens of times inside subshells. The test file is therefore
# linted without -x, and its SC2154/SC2034 findings are excluded - they are the
# harness pattern "assign globals, then source the libs in a subshell", which
# the linter cannot follow without -x.
#
# Usage: tests/lint.sh [file ...]   (defaults to every script of the project)
#
set -Eeuo pipefail

baseDir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$baseDir"

readonly lintTimeoutSec=120
readonly smokeExcludes="SC2154,SC2034"

checked=0
failed=0

function lintReport {
    local file="$1"
    local message="$2"

    failed=$((failed + 1))
    printf 'not ok - %s\n' "$file" >&2
    [[ -z "$message" ]] || printf '%s\n' "$message" >&2
}

function lintFile {
    local file="$1"
    local output=""
    local status=0
    local -a shellcheckArgs=(-S warning)

    checked=$((checked + 1))

    if [[ ! -f "$file" ]]; then
        lintReport "$file" "file not found"
        return 0
    fi

    if ! output="$(bash -n "$file" 2>&1)"; then
        lintReport "$file" "$output"
        return 0
    fi

    case "$file" in
        tests/smoke.sh)
            shellcheckArgs+=(-e "$smokeExcludes")
            ;;
        *)
            shellcheckArgs+=(-x)
            ;;
    esac

    if output="$(timeout "$lintTimeoutSec" \
        shellcheck "${shellcheckArgs[@]}" "$file" 2>&1)"; then
        printf 'ok - %s\n' "$file"
        return 0
    else
        status=$?
    fi

    if ((status == 124)); then
        lintReport "$file" "shellcheck timed out after ${lintTimeoutSec}s"
        return 0
    fi
    lintReport "$file" "$output"
}

if ! command -v shellcheck >/dev/null 2>&1; then
    printf 'Error: shellcheck is not installed (apt install shellcheck).\n' >&2
    exit 1
fi

if (($# > 0)); then
    files=("$@")
else
    files=(lib/*.sh autodesk_fusion_installer_x86-64.sh tests/*.sh)
fi

for file in "${files[@]}"; do
    lintFile "$file"
done

if ((failed > 0)); then
    printf '%d of %d file(s) failed the static checks.\n' "$failed" "$checked" >&2
    exit 1
fi

printf 'All static checks passed (%d files).\n' "$checked"

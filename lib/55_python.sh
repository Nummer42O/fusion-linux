# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Proton Python interpreter resolution and provisioning.
#
# The bundled umu-protonfixes requires Python 3.12 or newer (PEP 695 type
# aliases and datetime.UTC), while Ubuntu 22.04 ships Python 3.10. The system
# interpreter is used when it is new enough; otherwise a pinned CPython build is
# provisioned through pyenv. The interpreter is exposed through shims in the
# installation directory and only that directory is prepended to PATH when
# Proton runs, so nothing else on the system sees the shim.
#

pythonPyenvBin=""
pythonPyenvRootPath=""
pythonProtonInterpreter=""
pythonProtonManaged=""

function pythonFindPyenv {
    local candidate

    candidate="$(command -v pyenv 2>/dev/null || true)"
    if [[ -n "$candidate" ]]; then
        printf '%s' "$candidate"
        return 0
    fi

    candidate="${PYENV_ROOT:-$HOME/.pyenv}/bin/pyenv"
    if [[ -x "$candidate" ]]; then
        printf '%s' "$candidate"
        return 0
    fi

    return 1
}

function pythonResolvePyenv {
    local bin

    [[ -n "$pythonPyenvRootPath" ]] && return 0

    bin="$(pythonFindPyenv)" || return 1
    pythonPyenvBin="$bin"

    if ! pythonPyenvRootPath="$(
        PYENV_ROOT="${PYENV_ROOT:-$HOME/.pyenv}" "$bin" root 2>/dev/null
    )"; then
        pythonPyenvRootPath="${PYENV_ROOT:-$HOME/.pyenv}"
    fi

    [[ -n "$pythonPyenvRootPath" ]]
}

function pythonInterpreterSupported {
    local interpreter="$1"

    [[ -x "$interpreter" ]] || return 1
    "$interpreter" -c \
        'import sys; minimum = tuple(int(part) for part in sys.argv[1].split(".")); raise SystemExit(0 if sys.version_info[:2] >= minimum else 1)' \
        "$afiProtonPythonMinVersion" >/dev/null 2>&1
}

function pythonSystemInterpreter {
    local candidate
    local resolved

    candidate="$(command -v python3 2>/dev/null || true)"
    [[ -n "$candidate" ]] || return 1
    pythonInterpreterSupported "$candidate" || return 1

    # Resolve pyenv shims and other wrappers to the real interpreter so the
    # generated shim does not depend on the user's pyenv selection at run time.
    resolved="$("$candidate" -c 'import sys; print(sys.executable)' 2>/dev/null || true)"
    if [[ -n "$resolved" ]] && pythonInterpreterSupported "$resolved"; then
        printf '%s' "$resolved"
        return 0
    fi

    printf '%s' "$candidate"
}

function pythonPyenvInterpreter {
    pythonResolvePyenv || return 1
    printf '%s' "$pythonPyenvRootPath/versions/$afiDefaultPythonVersion/bin/python3"
}

# Resolves the interpreter used to run Proton. Prefers a system python3 that is
# new enough, then the pinned pyenv version. Returns 1 when neither is usable.
function pythonResolveProtonInterpreter {
    local candidate

    pythonProtonInterpreter=""
    pythonProtonManaged=""

    candidate="$(pythonSystemInterpreter || true)"
    if [[ -n "$candidate" ]]; then
        pythonProtonInterpreter="$candidate"
        pythonProtonManaged="system"
        return 0
    fi

    candidate="$(pythonPyenvInterpreter || true)"
    if [[ -n "$candidate" && -x "$candidate" ]]; then
        pythonProtonInterpreter="$candidate"
        pythonProtonManaged="pyenv"
        return 0
    fi

    return 1
}

function pythonProtonCheck {
    [[ "${optRuntime:-wine}" == "proton" ]] || return 0
    pythonResolveProtonInterpreter || return 1
    [[ -x "$afiInstallDir/bin/python3" && -x "$afiInstallDir/bin/python" ]] || return 1
    grep -qF -- "$pythonProtonInterpreter" "$afiInstallDir/bin/python3" 2>/dev/null \
        || return 1
    grep -qF -- "$pythonProtonInterpreter" "$afiInstallDir/bin/python" 2>/dev/null \
        || return 1
}

function pythonBuildDepsReady {
    local package

    for package in "${afiPythonBuildPackages[@]}"; do
        packagePlanIsInstalled "$package" || return 1
    done

    return 0
}

# Plans and installs the CPython build dependencies, but only when the system
# interpreter is too old and the pinned pyenv version is not installed yet.
function pythonPlanBuildDeps {
    pythonResolveProtonInterpreter && return 0

    if ((optOffline == 1)); then
        return 0
    fi

    if ! pythonResolvePyenv; then
        if ((optDryRun == 1)); then
            logWarn "pyenv is not available; a real run would stop here."
            return 0
        fi
        die "pyenv is required to provision Python $afiDefaultPythonVersion for Proton." \
            "$afiExitError" \
            "Install pyenv (https://github.com/pyenv/pyenv) and make sure it is available in PATH."
    fi

    depsPlanPython
    if ! packagePlanConfirm "python" \
        "Install the CPython build dependencies for Proton?"; then
        die "The CPython build dependencies were declined." "$afiExitError" \
            "Install Python $afiProtonPythonMinVersion+ or rerun without declining."
    fi
    systemAptInstall "python" "${afiPythonBuildPackages[@]}"
}

function pythonProvision {
    local logFile="$afiLogDir/python-build.log"
    local versionDir

    if ! pythonResolvePyenv; then
        die "pyenv is required to provision Python $afiDefaultPythonVersion for Proton." \
            "$afiExitError" \
            "Install pyenv (https://github.com/pyenv/pyenv) and make sure it is available in PATH."
    fi

    versionDir="$pythonPyenvRootPath/versions/$afiDefaultPythonVersion"
    if [[ -x "$versionDir/bin/python3" ]]; then
        logDebug "Python $afiDefaultPythonVersion is already available via pyenv."
        return 0
    fi

    if ((optOffline == 1)); then
        die "Python $afiDefaultPythonVersion is not installed and --offline is active." \
            "$afiExitError" \
            "Install it with 'pyenv install $afiDefaultPythonVersion' or rerun without --offline."
    fi

    ensureDir "$afiLogDir"
    logInfo "Installing CPython $afiDefaultPythonVersion with pyenv (this compiles for several minutes)..."
    if ! PYENV_ROOT="$pythonPyenvRootPath" "$pythonPyenvBin" install \
        --skip-existing "$afiDefaultPythonVersion" >>"$logFile" 2>&1; then
        die "pyenv could not install Python $afiDefaultPythonVersion." \
            "$afiExitError" \
            "See $logFile."
    fi

    [[ -x "$versionDir/bin/python3" ]] \
        || die "Python $afiDefaultPythonVersion is missing after the pyenv install." \
            "$afiExitError"

    stateRecordSystem "python" \
        "provisioned CPython $afiDefaultPythonVersion with pyenv"
    stateRecordArtifact "$versionDir"
    # Only versions this installer created are ever removed again; an existing
    # pyenv version is left to the user.
    stateAddUndo "removePyenvVersion|$afiDefaultPythonVersion|$pythonPyenvRootPath"
}

function pythonWriteShimFile {
    local path="$1"
    local content="$2"
    local action="created"

    [[ -e "$path" ]] && action="modified"
    ensureDir "$(dirname -- "$path")"
    printf '%s' "$content" >"$path" \
        || die "Could not write the Proton Python shim: $path" "$afiExitError"
    chmod 0755 "$path"
    stateRecordFile "$action" "$path"
}

function pythonWriteShim {
    local content

    content="#!/usr/bin/env bash
set -euo pipefail

exec $(printf '%q' "$pythonProtonInterpreter") \"\$@\"
"

    pythonWriteShimFile "$afiInstallDir/bin/python3" "$content"
    pythonWriteShimFile "$afiInstallDir/bin/python" "$content"
}

function pythonProtonPrepare {
    local pythonVersion

    [[ "${optRuntime:-wine}" == "proton" ]] || return 0

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would prepare the Proton Python interpreter"
        if pythonResolveProtonInterpreter; then
            logInfo "[dry-run] would use $pythonProtonManaged Python: $pythonProtonInterpreter"
        else
            logInfo "[dry-run] would install CPython $afiDefaultPythonVersion with pyenv"
        fi
        logInfo "[dry-run] would write the Proton Python shims in $afiInstallDir/bin"
        return 0
    fi

    if ! pythonResolveProtonInterpreter; then
        # A resumed installation may have marked the dependency step done before
        # this step existed, so make sure the build dependencies are present.
        if ! pythonBuildDepsReady; then
            pythonPlanBuildDeps
        fi
        pythonProvision
        pythonResolveProtonInterpreter \
            || die "No Python $afiProtonPythonMinVersion+ interpreter is available for Proton." \
                "$afiExitError"
    fi

    pythonVersion="$("$pythonProtonInterpreter" -c \
        'import sys; print("%d.%d.%d" % sys.version_info[:3])' 2>/dev/null || true)"
    [[ -n "$pythonVersion" ]] || pythonVersion="${afiDefaultPythonVersion}"

    pythonWriteShim

    stateManifestSet "pythonVersion" "$pythonVersion"
    stateManifestSet "pythonInterpreter" "$pythonProtonInterpreter"
    stateManifestSet "pythonManaged" "$pythonProtonManaged"
    stateRecordSystem "python" "$pythonProtonManaged $pythonProtonInterpreter"
    summaryAddNote "Proton Python: $pythonVersion ($pythonProtonManaged)"
    logSuccess "Proton Python: $pythonVersion ($pythonProtonManaged) via $afiInstallDir/bin/python3"
}


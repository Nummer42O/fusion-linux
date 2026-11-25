# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Patched Wine and Proton build pipelines.
#

readonly afiWineSourceUrl="https://gitlab.winehq.org/wine/wine.git"
readonly afiProtonSourceUrl="https://github.com/GloriousEggroll/proton-ge-custom.git"

function buildWineVersion {
    local output
    local version=""

    output="$(wine --version 2>/dev/null | head -n1 || true)"
    if [[ -n "$output" ]]; then
        version="${output#wine-}"
        version="${version%% *}"
        version="${version%%-*}"
    fi

    [[ -n "$version" ]] || version="$afiDefaultWineVersion"
    printf '%s' "$version"
}

function buildCleanWine {
    if [[ -f "$afiWineSourceDir/Makefile" ]]; then
        ( cd "$afiWineSourceDir" && make distclean ) || true
    fi
    rm -rf -- "$afiWineBuildDir"
}

function buildWine {
    local wineVersion
    local patchFile

    wineVersion="$(buildWineVersion)"

    if [[ -x "$afiWineBuildDir/bin/wine" && "$optBuildClean" -eq 0 ]]; then
        logSuccess "Patched Wine already exists: $afiWineBuildDir/bin/wine"
        stateRecordArtifact "$afiWineBuildDir/bin/wine"
        return 0
    fi

    depsRunBuild wine

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would build patched Wine $wineVersion"
        stateRecordArtifact "$afiWineBuildDir/bin/wine"
        return 0
    fi

    if ((optBuildClean == 1)); then
        logInfo "Cleaning the previous Wine build..."
        buildCleanWine
    fi

    if [[ ! -d "$afiWineSourceDir/.git" ]]; then
        if [[ -e "$afiWineSourceDir" ]]; then
            die "Wine source directory exists but is not a git checkout: $afiWineSourceDir" \
                "$afiExitError" \
                "Remove it or choose another work directory."
        fi
        runCmd "Cloning Wine $wineVersion source" \
            git clone --depth=1 --branch "wine-$wineVersion" \
            "$afiWineSourceUrl" "$afiWineSourceDir"
    else
        logInfo "Using existing Wine source: $afiWineSourceDir"
    fi

    stepBegin 3 "Applying the Fusion Wine patch"
    patchEnsureCaptionlessPatch
    patchFile="$afiCaptionlessPatchPath"
    patchApply "$afiWineSourceDir" "$patchFile"
    stepEnd "ok"

    stepBegin 3 "Configuring Wine"
    if ! ( cd "$afiWineSourceDir" && ./configure \
        --prefix="$afiWineBuildDir" \
        CC="ccache gcc" \
        CXX="ccache g++" \
        i386_CC="ccache i686-w64-mingw32-gcc" \
        x86_64_CC="ccache x86_64-w64-mingw32-gcc" \
        --enable-archs=i386,x86_64 \
        --disable-tests ); then
        stepEnd "fail"
        die "Wine configure failed." "$afiExitError"
    fi
    stepEnd "ok"

    stepBegin 3 "Compiling and installing Wine"
    if ! ( cd "$afiWineSourceDir" && make -j"$optJobs" ); then
        stepEnd "fail"
        die "Wine compilation failed." "$afiExitError"
    fi
    if ! ( cd "$afiWineSourceDir" && make install ); then
        stepEnd "fail"
        die "Wine installation failed." "$afiExitError"
    fi
    stepEnd "ok"

    stateRecordArtifact "$afiWineBuildDir/bin/wine"
    stateRecordSystem "build" "patched Wine $wineVersion"
    logSuccess "Patched Wine build complete: $afiWineBuildDir"
}

function buildProtonNativePlaceholder {
    local buildName="${optProtonVersion:-$afiDefaultProtonVersion}"
    local spikeScript="$afiInstallerDir/spike/proton-native/run.sh"

    if ((optDryRun == 1)); then
        packagePlanReset
        depsPlanProtonBuild
        packagePlanPrint "build-proton"
        logInfo "[dry-run] native Proton build requires the spike script: $spikeScript"
        stateRecordArtifact "$afiProtonBuildDir/${buildName}.tar.gz"
        return 0
    fi

    logInfo "Native Proton builds are not implemented yet."
    logInfo "Verified host requirements so far (see spike/proton-native/):"
    logInfo "  - i686-linux-gnu-gcc for the i386 dav1d/libsoup meson builds"
    logInfo "  - i686-w64-mingw32-g{cc,++} and x86_64-w64-mingw32-g++ for wine-mono"
    logInfo "Run the manual spike script before enabling this path: $spikeScript"
    die "Native Proton build is not implemented yet." \
        "$afiExitNotImplemented" \
        "Use --build-mode=container, or run the spike script and report its log."
}

function buildProton {
    local mode="$optBuildMode"
    local buildName="${optProtonVersion:-$afiDefaultProtonVersion}"
    local tarFile="$afiProtonBuildDir/${buildName}.tar.gz"

    if [[ "$mode" == "auto" ]]; then
        if command -v docker >/dev/null 2>&1 \
            || command -v podman >/dev/null 2>&1; then
            mode="container"
        else
            mode="native"
        fi
        logInfo "Selected Proton build mode: $mode"
    fi

    if [[ "$mode" == "native" ]]; then
        buildProtonNativePlaceholder
        return 0
    fi

    if [[ -f "$tarFile" && "$optBuildClean" -eq 0 ]]; then
        logSuccess "Patched Proton archive already exists: $tarFile"
        stateRecordArtifact "$tarFile"
        return 0
    fi

    depsRunBuild proton

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would build patched Proton $buildName"
        stateRecordArtifact "$tarFile"
        return 0
    fi

    if ((optBuildClean == 1)); then
        logInfo "Cleaning the previous Proton build..."
        rm -rf -- "$afiProtonBuildDir"
    fi

    stepBegin 4 "Preparing Proton source"
    if [[ ! -d "$afiProtonSourceDir/.git" ]]; then
        if [[ -e "$afiProtonSourceDir" ]]; then
            die "Proton source directory exists but is not a git checkout: $afiProtonSourceDir" \
                "$afiExitError" \
                "Remove it or choose another work directory."
        fi
        runCmd "Cloning Proton GE source" \
            git clone --recurse-submodules "$afiProtonSourceUrl" "$afiProtonSourceDir"
    else
        logInfo "Using existing Proton source: $afiProtonSourceDir"
    fi
    if ! ( cd "$afiProtonSourceDir" && bash patches/protonprep-valve-staging.sh ); then
        stepEnd "fail"
        die "Proton source preparation failed." "$afiExitError"
    fi
    stepEnd "ok"

    stepBegin 4 "Applying the Fusion Proton patch"
    patchEnsureCaptionlessPatch
    patchApply "$afiProtonSourceDir/wine" "$afiCaptionlessPatchPath"
    stepEnd "ok"

    ensureDir "$afiProtonBuildDir"

    stepBegin 4 "Configuring Proton"
    if ! ( cd "$afiProtonBuildDir" \
        && "$afiProtonSourceDir/configure.sh" \
            --build-name="$buildName" ); then
        stepEnd "fail"
        die "Proton configure failed." "$afiExitError"
    fi
    stepEnd "ok"

    stepBegin 4 "Compiling Proton"
    if ! ( cd "$afiProtonBuildDir" && make -j"$optJobs" redist ); then
        stepEnd "fail"
        die "Proton compilation failed." "$afiExitError"
    fi
    stepEnd "ok"

    if [[ ! -f "$tarFile" ]]; then
        die "Proton build finished but the archive is missing: $tarFile" \
            "$afiExitError"
    fi

    stateRecordArtifact "$tarFile"
    stateRecordSystem "build" "patched Proton $buildName"
    logSuccess "Patched Proton build complete: $tarFile"
}

function buildRun {
    case "$optBuildTarget" in
        wine)
            buildWine
            ;;
        proton)
            buildProton
            ;;
        *)
            die "No build target selected." "$afiExitUsage"
            ;;
    esac
}

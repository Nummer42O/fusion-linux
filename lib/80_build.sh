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

function buildProtonEngine {
    if command -v docker >/dev/null 2>&1; then
        printf 'docker'
    elif command -v podman >/dev/null 2>&1; then
        printf 'podman'
    fi
}

function buildProton {
    local buildName="${optProtonVersion:-$afiDefaultProtonVersion}"
    local tarFile="$afiProtonBuildDir/${buildName}.tar.gz"
    local engine

    if [[ -f "$tarFile" && "$optBuildClean" -eq 0 ]]; then
        logSuccess "Patched Proton archive already exists: $tarFile"
        stateRecordArtifact "$tarFile"
        return 0
    fi

    # The Proton build always runs in the SteamRT container. A native build would
    # have to replicate that image's toolchain on the host (i686 cross-GCC for the
    # dav1d/libsoup i386 builds, MinGW C/C++ for wine-mono, afdko/fontTools for the
    # bundled fonts and the Meson bundled with the source); it was prototyped and
    # dropped as impractical.
    engine="$(buildProtonEngine)"
    if [[ -z "$engine" && "$optDryRun" -eq 0 ]]; then
        die "Docker or Podman is required for the Proton build." \
            "$afiExitError" \
            "Install Docker or Podman; the build runs in the SteamRT container."
    fi
    logInfo "Proton build: container engine ${engine:-none}, SteamRT image"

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
            --build-name="$buildName" \
            --container-engine="$engine" ); then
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

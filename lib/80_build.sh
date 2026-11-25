# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Patched Wine and Proton build pipelines.
#

readonly afiWineSourceUrl="https://gitlab.winehq.org/wine/wine.git"
readonly afiProtonSourceUrl="https://github.com/GloriousEggroll/proton-ge-custom.git"
readonly afiProtonImagePrefix="registry.gitlab.steamos.cloud/proton/steamrt"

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

# The Proton build always runs in the SteamRT container (see README.md). Only
# Docker is supported; Podman and other Docker wrappers are not.
function buildProtonDockerMode {
    local securityOptions

    if ! command -v docker >/dev/null 2>&1; then
        printf 'absent'
        return 0
    fi

    if ! securityOptions="$(docker info --format '{{.SecurityOptions}}' 2>/dev/null)"; then
        printf 'unreachable'
        return 0
    fi

    if [[ "$securityOptions" == *rootless* ]]; then
        printf 'rootless'
    else
        printf 'rootful'
    fi
}

function buildProtonDockerHint {
    local mode="$1"

    case "$mode" in
        absent)
            printf 'Install Docker; Podman and other Docker wrappers are not supported.'
            ;;
        unreachable)
            printf 'Start the Docker daemon (rootful: sudo systemctl start docker, rootless: systemctl --user start docker) and retry.'
            ;;
        *)
            printf 'Check the Docker installation and retry.'
            ;;
    esac
}

# SteamRT images are ~9.5 GB and only needed while building, which is why
# --remove-build-image exists.
function buildProtonImages {
    command -v docker >/dev/null 2>&1 || return 0

    docker image ls --format '{{.Repository}}:{{.Tag}}' 2>/dev/null \
        | awk -v prefix="$afiProtonImagePrefix" \
            'index($0, prefix) == 1 && $0 !~ /:<none>$/'
}

# Called only after the last build phase succeeded, so an interrupted or failed
# build never deletes an image that may still be needed. Images that are still
# present afterwards are recorded in the manifest; removed images (or images
# that were never pulled) leave no entry.
function buildProtonFinalizeImages {
    local image
    local images=()
    local kept=()

    mapfile -t images < <(buildProtonImages)
    ((${#images[@]} > 0)) || return 0

    if ((optRemoveBuildImage == 1)); then
        if ((optDryRun == 1)); then
            for image in "${images[@]}"; do
                logInfo "[dry-run] would remove build image $image"
            done
            return 0
        fi

        for image in "${images[@]}"; do
            if docker image rm -- "$image" >/dev/null 2>&1; then
                logSuccess "Removed build image: $image"
                stateJournal "image" "removed" "$image"
            else
                logWarn "Could not remove build image: $image"
                kept+=("$image")
            fi
        done
    else
        kept=("${images[@]}")
    fi

    for image in "${kept[@]}"; do
        stateRecordArtifact "docker-image:$image"
    done
}

function buildProton {
    local buildName="${optProtonVersion:-$afiDefaultProtonVersion}"
    local tarFile="$afiProtonBuildDir/${buildName}.tar.gz"
    local stepTotal=4
    local dockerMode

    if [[ -f "$tarFile" && "$optBuildClean" -eq 0 ]]; then
        logSuccess "Patched Proton archive already exists: $tarFile"
        stateRecordArtifact "$tarFile"
        buildProtonFinalizeImages
        return 0
    fi

    dockerMode="$(buildProtonDockerMode)"
    case "$dockerMode" in
        rootless|rootful)
            logInfo "Proton build: Docker ($dockerMode), SteamRT image"
            ;;
        *)
            if ((optDryRun == 1)); then
                logWarn "Docker is not usable ($dockerMode); a real build would stop here."
                logInfo "Proton build: Docker ($dockerMode), SteamRT image"
            else
                die "The Proton build requires Docker ($dockerMode)." \
                    "$afiExitError" \
                    "$(buildProtonDockerHint "$dockerMode")"
            fi
            ;;
    esac

    if ((optRemoveBuildImage == 1)); then
        stepTotal=5
    fi

    depsRunBuild proton

    if ((optDryRun == 1)); then
        logInfo "[dry-run] would build patched Proton $buildName"
        stateRecordArtifact "$tarFile"
        buildProtonFinalizeImages
        return 0
    fi

    if ((optBuildClean == 1)); then
        logInfo "Cleaning the previous Proton build..."
        rm -rf -- "$afiProtonBuildDir"
    fi

    stepBegin "$stepTotal" "Preparing Proton source"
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

    stepBegin "$stepTotal" "Applying the Fusion Proton patch"
    patchEnsureCaptionlessPatch
    patchApply "$afiProtonSourceDir/wine" "$afiCaptionlessPatchPath"
    stepEnd "ok"

    ensureDir "$afiProtonBuildDir"

    stepBegin "$stepTotal" "Configuring Proton"
    if ! ( cd "$afiProtonBuildDir" \
        && "$afiProtonSourceDir/configure.sh" \
            --build-name="$buildName" \
            --container-engine="docker" ); then
        stepEnd "fail"
        die "Proton configure failed." "$afiExitError"
    fi
    stepEnd "ok"

    stepBegin "$stepTotal" "Compiling Proton"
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

    # The last phase: images are only removed once everything above succeeded.
    if ((optRemoveBuildImage == 1)); then
        stepBegin "$stepTotal" "Removing the SteamRT build image"
        buildProtonFinalizeImages
        stepEnd "ok"
    else
        buildProtonFinalizeImages
    fi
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

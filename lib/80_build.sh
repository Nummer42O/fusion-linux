# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Patched Wine and Proton build pipelines.
#

readonly afiWineSourceUrl="https://gitlab.winehq.org/wine/wine.git"
readonly afiProtonSourceUrl="https://github.com/GloriousEggroll/proton-ge-custom.git"
readonly afiProtonImagePrefix="registry.gitlab.steamos.cloud/proton/steamrt"
readonly afiProtonImageRecordName=".steamrt-image"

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

    stepBegin 3 "Applying the Fusion Wine patches"
    patchEnsureCaptionlessPatch
    patchFile="$afiCaptionlessPatchPath"
    patchApply "$afiWineSourceDir" "$patchFile"
    patchEnsureOffscreenSwapPatch
    patchApply "$afiWineSourceDir" "$afiOffscreenSwapPatchPath"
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

# The SteamRT image this build uses is resolved from the generated Makefile
# (configure.sh bakes STEAMRT_IMAGE into it, otherwise Makefile.in's default
# applies; its own get-steamrt-image target prints exactly the reference that
# `make redist` will use). The reference and image ID are persisted next to the
# build output so a later --remove-build-image can target exactly this version,
# even when the tag has moved in the meantime.
function buildProtonImageRecordFile {
    printf '%s\n' "$afiProtonBuildDir/$afiProtonImageRecordName"
}

function buildProtonImageRecordGet {
    local key="$1"
    local file

    file="$(buildProtonImageRecordFile)"
    [[ -f "$file" ]] || return 0
    awk -v key="$key" \
        'index($0, key "=") == 1 { print substr($0, length(key) + 2); exit }' \
        "$file"
}

function buildProtonImageFromMakefile {
    local buildDir="$afiProtonBuildDir"

    [[ -f "$buildDir/Makefile" ]] || return 0
    command -v make >/dev/null 2>&1 || return 0
    make --silent --no-print-directory -C "$buildDir" --file Makefile \
        get-steamrt-image 2>/dev/null | tail -n1
}

function buildProtonImageRef {
    local ref

    # The record describes what this build actually used; the Makefile is only
    # consulted when no record exists yet (or after --clean).
    ref="$(buildProtonImageRecordGet ref)"
    [[ -n "$ref" ]] || ref="$(buildProtonImageFromMakefile)"
    printf '%s' "$ref"
}

function buildProtonImageSave {
    local ref="$1"
    local id
    local file
    local tmp

    [[ -n "$ref" ]] || return 0
    file="$(buildProtonImageRecordFile)"
    [[ -d "$afiProtonBuildDir" ]] || return 0
    id="$(docker image inspect --format '{{.Id}}' "$ref" 2>/dev/null || true)"

    tmp="$file.tmp.$$"
    if {
        printf 'ref=%s\n' "$ref"
        if [[ -n "$id" ]]; then
            printf 'id=%s\n' "$id"
        fi
    } >"$tmp" 2>/dev/null; then
        mv -f -- "$tmp" "$file" 2>/dev/null || rm -f -- "$tmp"
    else
        rm -f -- "$tmp"
    fi
}

# Records the SteamRT image this build used, or removes exactly that image when
# --remove-build-image was given. Called only after the last build phase
# succeeded, so a failed or interrupted build never deletes a still needed
# image. A removed image, or one that was never pulled, leaves no manifest
# entry; a kept image is recorded as `docker-image:<ref>`.
function buildProtonFinalizeImages {
    local ref
    local id

    ref="$(buildProtonImageRef)"
    if [[ -z "$ref" ]]; then
        if ((optRemoveBuildImage == 1)); then
            logWarn "No SteamRT image recorded for this build; nothing to remove."
        fi
        return 0
    fi

    if [[ "$ref" != "$afiProtonImagePrefix"* ]]; then
        logWarn "Refusing to handle unexpected image reference: $ref"
        return 0
    fi

    id="$(docker image inspect --format '{{.Id}}' "$ref" 2>/dev/null || true)"
    if [[ -z "$id" ]]; then
        logDebug "SteamRT image is not present locally: $ref"
        return 0
    fi

    buildProtonImageSave "$ref"

    if ((optRemoveBuildImage == 1)); then
        if ((optDryRun == 1)); then
            logInfo "[dry-run] would remove build image $ref"
            return 0
        fi

        # Removing by ID pins this exact version; the reference is only a
        # fallback for images that carry several tags.
        if docker image rm -- "$id" >/dev/null 2>&1 \
            || docker image rm -- "$ref" >/dev/null 2>&1; then
            logSuccess "Removed build image: $ref"
            stateJournal "image" "removed" "$ref"
            return 0
        fi
        logWarn "Could not remove build image: $ref"
    fi

    stateRecordArtifact "docker-image:$ref"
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

    # Remember which image this build uses (the reference already exists locally
    # at this point: configure.sh pulls it while checking the container engine),
    # so a later --remove-build-image can target exactly this version.
    buildProtonImageSave "$(buildProtonImageFromMakefile)"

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

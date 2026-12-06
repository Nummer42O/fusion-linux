# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Package plans and system package resolution.
# The actual apt implementation follows in Phase 2.
#

afiPackagePlanGroups=()
afiPackagePlanEntries=()

afiCorePackages=(
    ca-certificates
    cabextract
    coreutils
    curl
    gawk
    gpg
    lsb-release
    mesa-utils
    mokutil
    p7zip
    p7zip-full
    pciutils
    python3
    samba
    wget
    winbind
    xdg-utils
    bc
    x11-xserver-utils
    desktop-file-utils
)
afiSpacenavdPackages=(spacenavd libspnav0)
afiWinePackages=(winehq-staging)
afiWineBuildPackages=(
    build-essential
    bison
    ccache
    flex
    g++-mingw-w64-i686
    g++-mingw-w64-x86-64
    g++-multilib
    gcc-mingw-w64-i686
    gcc-mingw-w64-x86-64
    gcc-multilib
    gettext
    git
    libasound2-dev
    libcapi20-dev
    libcups2-dev
    libdbus-1-dev
    libfontconfig1-dev
    libfreetype6-dev
    libgl1-mesa-dev
    libglu1-mesa-dev
    libgnutls28-dev
    libgphoto2-dev
    libgsm1-dev
    libice-dev
    libjpeg-dev
    libkrb5-dev
    liblcms2-dev
    libldap2-dev
    libmpg123-dev
    libncurses-dev
    libopenal-dev
    libosmesa6-dev
    libpcap-dev
    libpng-dev
    libpulse-dev
    libsane-dev
    libsdl2-dev
    libsm-dev
    libtiff-dev
    libudev-dev
    libunwind-dev
    libusb-1.0-0-dev
    libv4l-dev
    libvulkan-dev
    libwayland-dev
    libx11-dev
    libxcomposite-dev
    libxcursor-dev
    libxext-dev
    libxfixes-dev
    libxft-dev
    libxi-dev
    libxinerama-dev
    libxkbcommon-dev
    libxml2-dev
    libxrandr-dev
    libxrender-dev
    libxslt1-dev
    libxt-dev
    libxxf86vm-dev
    pkg-config
    wayland-protocols
)
# CPython build dependencies for the pyenv fallback used by the Proton runtime.
# curl, git and ca-certificates come from the core runtime group.
afiPythonBuildPackages=(
    build-essential
    libbz2-dev
    libffi-dev
    liblzma-dev
    libncurses-dev
    libreadline-dev
    libsqlite3-dev
    libssl-dev
    xz-utils
    zlib1g-dev
)
# Host packages umu-launcher and the Steam Runtime expect for Proton's 32-bit
# graphics stack. The umu Python dependencies are bundled in its zipapp.
afiUmuPackages=(
    libgl1-mesa-dri:i386
    libglx-mesa0:i386
    libzstd1
)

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

function systemEnsureDir {
    local dir="$1"
    local mode="${2:-0755}"

    if ((optDryRun == 1)); then
        logInfo "[dry-run] ensure directory $dir ($mode)"
        return 0
    fi

    asRoot install -d -m "$mode" -- "$dir" \
        || die "Could not create directory: $dir" "$afiExitError"
}

function systemBackupFile {
    local source="$1"
    local backup

    [[ -e "$source" ]] || return 1
    ((optDryRun == 1)) && return 0

    ensureDir "$afiStateHome/backups"
    backup="$afiStateHome/backups/$(date +%Y%m%d-%H%M%S)-$(basename -- "$source")"
    asRoot cp -a -- "$source" "$backup" \
        || die "Could not back up: $source" "$afiExitError"
    printf '%s' "$backup"
}

function systemInstallFile {
    local source="$1"
    local dest="$2"
    local mode="${3:-0644}"
    local action="created"
    local backup=""

    [[ -n "$source" && -n "$dest" ]] \
        || die "systemInstallFile requires a source and destination." "$afiExitError"
    [[ -e "$dest" ]] && action="modified"

    if ((optDryRun == 1)); then
        stateRecordFile "$action" "$dest"
        if [[ "$action" == "modified" ]]; then
            stateAddUndo "restoreFile|$dest|dry-run-backup"
        else
            stateAddUndo "removeFile|$dest"
        fi
        logInfo "[dry-run] install $source -> $dest"
        return 0
    fi

    if [[ "$action" == "modified" ]]; then
        backup="$(systemBackupFile "$dest")"
        stateAddUndo "restoreFile|$dest|$backup"
    else
        stateAddUndo "removeFile|$dest"
    fi

    systemEnsureDir "$(dirname -- "$dest")" 0755
    asRoot install -D -m "$mode" -- "$source" "$dest" \
        || die "Could not install file: $dest" "$afiExitError"
    stateRecordFile "$action" "$dest"
}

function systemWriteFile {
    local dest="$1"
    local mode="$2"
    local content="$3"
    local tmp

    if ((optDryRun == 1)); then
        local action="created"
        [[ -e "$dest" ]] && action="modified"
        stateRecordFile "$action" "$dest"
        if [[ "$action" == "modified" ]]; then
            stateAddUndo "restoreFile|$dest|dry-run-backup"
        else
            stateAddUndo "removeFile|$dest"
        fi
        logInfo "[dry-run] write $dest"
        return 0
    fi

    tmp="$(mktemp)"
    printf '%s' "$content" >"$tmp"
    systemInstallFile "$tmp" "$dest" "$mode"
    rm -f -- "$tmp"
}

function systemRemoveFile {
    local path="$1"
    local backup

    [[ -e "$path" ]] || return 0

    if ((optDryRun == 1)); then
        stateRecordFile "removed" "$path"
        logInfo "[dry-run] remove $path"
        return 0
    fi

    backup="$(systemBackupFile "$path")"
    asRoot rm -f -- "$path" \
        || die "Could not remove file: $path" "$afiExitError"
    stateRecordFile "removed" "$path"
    stateAddUndo "restoreFile|$path|$backup"
}

function systemAptInstall {
    local group="$1"
    shift
    local requested=("$@")
    local packages=()
    local package
    local skipped=0

    ((${#requested[@]} > 0)) || return 0

    # Only hand over what is actually missing: apt-get is still invoked for the
    # whole list otherwise, which needs root even when nothing has to change.
    for package in "${requested[@]}"; do
        if packagePlanIsInstalled "$package"; then
            skipped=$((skipped + 1))
            continue
        fi
        packages+=("$package")
    done

    if ((${#packages[@]} == 0)); then
        logInfo "All $group packages are already installed; nothing to do."
        return 0
    fi

    ((skipped == 0)) || logInfo "$skipped of ${#requested[@]} $group packages are already installed."

    if ((optDryRun == 1)); then
        for package in "${packages[@]}"; do
            stateRecordPackage "installed" "$package"
        done
        stateRecordSystem "apt" "would install $group: ${packages[*]}"
        stateAddUndo "removePackages|apt|${packages[*]}"
        logInfo "[dry-run] apt-get install -y ${packages[*]}"
        return 0
    fi

    logInfo "Installing packages ($group): ${packages[*]}"
    asRoot env DEBIAN_FRONTEND=noninteractive apt-get install -y \
        --install-recommends "${packages[@]}" \
        || die "apt-get install failed for group: $group" "$afiExitError"

    for package in "${packages[@]}"; do
        if packagePlanIsInstalled "$package"; then
            stateRecordPackage "installed" "$package"
        else
            logWarn "Package not reported as installed: $package"
        fi
    done

    stateRecordSystem "apt" "installed $group: ${packages[*]}"
    stateAddUndo "removePackages|apt|${packages[*]}"
}

function systemAptUpdate {
    if ((optDryRun == 1)); then
        stateRecordSystem "apt" "would refresh package lists"
        logInfo "[dry-run] apt-get update"
        return 0
    fi

    logInfo "Refreshing apt package lists..."
    asRoot env DEBIAN_FRONTEND=noninteractive apt-get update \
        || die "apt-get update failed." "$afiExitError"
    stateRecordSystem "apt" "refreshed package lists"
}

function systemAddArchitecture {
    local arch="$1"

    if grep -qx "$arch" <<<"$(dpkg --print-foreign-architectures 2>/dev/null || true)"; then
        return 0
    fi

    if ((optDryRun == 1)); then
        stateRecordSystem "architecture" "would add $arch"
        stateAddUndo "removeArchitecture|$arch"
        logInfo "[dry-run] dpkg --add-architecture $arch"
        return 0
    fi

    asRoot dpkg --add-architecture "$arch" \
        || die "Could not enable architecture: $arch" "$afiExitError"
    stateRecordSystem "architecture" "added $arch"
    stateAddUndo "removeArchitecture|$arch"
}

function systemAddWinehqRepository {
    local suite="${platformWinehqSuite:-}"
    local sourcePath
    local keyPath
    local tmpKey
    local tmpGpg
    local tmpSrc

    if [[ -z "$suite" ]]; then
        die "No WineHQ repository mapping is available for $platformName." \
            "$afiExitUnsupported" \
            "Use Ubuntu 22.04 or 24.04, or install Wine manually."
    fi

    sourcePath="/etc/apt/sources.list.d/winehq-${suite}.sources"
    keyPath="/etc/apt/keyrings/winehq-archive.key"

    if ((optDryRun == 1)); then
        stateRecordSystem "aptRepo" "would add the WineHQ $suite repository"
        stateAddUndo "removeFile|$sourcePath"
        stateAddUndo "removeFile|$keyPath"
        logInfo "[dry-run] add the WineHQ $suite repository"
        return 0
    fi

    tmpKey="$(mktemp)"
    tmpGpg="$(mktemp)"
    tmpSrc="$(mktemp)"

    if ! curl -fsSL https://dl.winehq.org/wine-builds/winehq.key -o "$tmpKey"; then
        rm -f -- "$tmpKey" "$tmpGpg" "$tmpSrc"
        die "Could not download the WineHQ signing key." "$afiExitError"
    fi

    if ! gpg --dearmor --yes --output "$tmpGpg" "$tmpKey"; then
        rm -f -- "$tmpKey" "$tmpGpg" "$tmpSrc"
        die "Could not convert the WineHQ signing key." "$afiExitError"
    fi

    if ! curl -fsSL \
        "https://dl.winehq.org/wine-builds/ubuntu/dists/${suite}/winehq-${suite}.sources" \
        -o "$tmpSrc"; then
        rm -f -- "$tmpKey" "$tmpGpg" "$tmpSrc"
        die "Could not download the WineHQ repository definition." "$afiExitError"
    fi

    systemInstallFile "$tmpGpg" "$keyPath" 0644
    systemInstallFile "$tmpSrc" "$sourcePath" 0644
    rm -f -- "$tmpKey" "$tmpGpg" "$tmpSrc"

    stateRecordSystem "aptRepo" "added the WineHQ $suite repository"
    systemAptUpdate
}

function systemEnableService {
    local service="$1"

    if systemctl is-enabled --quiet "$service" 2>/dev/null; then
        return 0
    fi

    if ((optDryRun == 1)); then
        stateRecordSystem "service" "would enable $service"
        stateAddUndo "disableService|$service"
        logInfo "[dry-run] systemctl enable --now $service"
        return 0
    fi

    asRoot systemctl enable --now "$service" \
        || die "Could not enable service: $service" "$afiExitError"
    stateRecordSystem "service" "enabled $service"
    stateAddUndo "disableService|$service"
}

function systemGsettingsSet {
    local schema="$1"
    local key="$2"
    local value="$3"
    local oldValue

    oldValue="$(gsettings get "$schema" "$key" 2>/dev/null || true)"

    if ((optDryRun == 1)); then
        stateRecordSystem "gsettings" "$schema.$key=$value (was $oldValue)"
        stateAddUndo "gsettingsSet|$schema|$key|$oldValue"
        logInfo "[dry-run] gsettings set $schema $key $value"
        return 0
    fi

    gsettings set "$schema" "$key" "$value" \
        || die "Could not set gsettings $schema $key." "$afiExitError"
    stateRecordSystem "gsettings" "$schema.$key=$value (was $oldValue)"
    stateAddUndo "gsettingsSet|$schema|$key|$oldValue"
}

function systemMimeDefault {
    local scheme="$1"
    local handler="$2"
    local oldHandler

    oldHandler="$(xdg-mime query default "$scheme" 2>/dev/null || true)"

    if ((optDryRun == 1)); then
        stateRecordSystem "mime" "$scheme=$handler (was $oldHandler)"
        stateAddUndo "mimeDefault|$scheme|$oldHandler"
        logInfo "[dry-run] xdg-mime default $handler $scheme"
        return 0
    fi

    xdg-mime default "$handler" "$scheme" 2>/dev/null || true
    stateRecordSystem "mime" "$scheme=$handler (was $oldHandler)"
    stateAddUndo "mimeDefault|$scheme|$oldHandler"
}

function depsWineVersionAtLeast {
    local required="$1"
    local output
    local version
    local major
    local minor
    local requiredMajor
    local requiredMinor

    output="$(wine --version 2>/dev/null | head -n1)"
    [[ -n "$output" ]] || return 1

    version="${output#wine-}"
    version="${version%% *}"
    version="${version%%-*}"
    major="${version%%.*}"
    minor="${version#*.}"
    minor="${minor%%.*}"
    requiredMajor="${required%%.*}"
    requiredMinor="${required#*.}"

    [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ ]] || return 1

    ((10#$major > 10#$requiredMajor)) && return 0
    ((10#$major == 10#$requiredMajor && 10#$minor >= 10#$requiredMinor))
}

function depsPlanCore {
    local package

    for package in "${afiCorePackages[@]}"; do
        packagePlanAdd "runtime" "$package" "required runtime tool"
    done
}

function depsPlanSpacenavd {
    local package

    for package in "${afiSpacenavdPackages[@]}"; do
        packagePlanAdd "spacenavd" "$package" "optional 3D mouse support"
    done
}

function depsPlanPython {
    local package

    for package in "${afiPythonBuildPackages[@]}"; do
        packagePlanAdd "python" "$package" \
            "CPython $afiDefaultPythonVersion build dependency"
    done
}

function depsPlanUmu {
    local package

    for package in "${afiUmuPackages[@]}"; do
        packagePlanAdd "umu" "$package" "umu-launcher / Steam Runtime host package"
    done
}

function depsEnsureWineRuntime {
    if depsWineVersionAtLeast "11.1"; then
        logSuccess "System Wine is already 11.1 or newer."
        return 0
    fi

    if [[ -z "${platformWinehqSuite:-}" ]]; then
        die "No WineHQ repository mapping is available for $platformName." \
            "$afiExitUnsupported" \
            "Use Ubuntu 22.04 or 24.04, or install Wine 11.1+ manually."
    fi

    packagePlanAdd "wine" "winehq-staging" "Wine runtime from WineHQ"
    if ! packagePlanConfirm "wine" \
        "Add the WineHQ repository and install Wine?"; then
        die "The Wine runtime was declined." "$afiExitError" \
            "Install Wine 11.1+ manually or rerun without declining."
    fi

    systemAddArchitecture "i386"
    systemAddWinehqRepository
    systemAptInstall "wine" "${afiWinePackages[@]}"

    if ((optDryRun == 0)) && ! depsWineVersionAtLeast "11.1"; then
        die "Wine 11.1 or newer is still not available after installation." \
            "$afiExitError"
    fi
}

function depsInstallFirefoxDeb {
    local keyUrl="https://packages.mozilla.org/apt/repo-signing-key.gpg"
    local keyFile="$afiDownloadDir/packages.mozilla.org.asc"
    local sourceFile="/etc/apt/sources.list.d/mozilla.list"
    local preferencesFile="/etc/apt/preferences.d/mozilla"

    [[ "${optFirefox:-keep}" == "deb" ]] || return 0

    if command -v snap >/dev/null 2>&1 \
        && snap list 2>/dev/null | grep -q '^firefox'; then
        logWarn "Snap Firefox remains installed; the Mozilla DEB package will be preferred."
    fi

    downloadFetch "packages.mozilla.org.asc" "$keyUrl"
    systemInstallFile "$keyFile" "/etc/apt/keyrings/packages.mozilla.org.asc" 0644

    systemWriteFile "$sourceFile" 0644 \
        "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main
"
    systemWriteFile "$preferencesFile" 0644 \
        "Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000
"

    systemAptUpdate
    systemAptInstall "firefox" "firefox"
    stateRecordSystem "firefox" "installed Mozilla DEB Firefox"
}

function depsRunInstall {
    packagePlanReset
    depsPlanCore

    if ! packagePlanConfirm "runtime" \
        "Install the required runtime packages?"; then
        die "The required runtime packages were declined." "$afiExitError"
    fi
    systemAptInstall "runtime" "${afiCorePackages[@]}"

    depsInstallFirefoxDeb

    if ((optWithSpacenavd == 1)); then
        depsPlanSpacenavd
        if packagePlanConfirm "spacenavd" \
            "Install the optional SpaceMouse support?"; then
            systemAptInstall "spacenavd" "${afiSpacenavdPackages[@]}"
            systemEnableService "spacenavd"
        else
            logWarn "Skipping optional SpaceMouse support."
        fi
    fi

    case "${optRuntime:-wine}" in
        wine)
            depsEnsureWineRuntime
            ;;
        proton)
            if ! grep -qx "i386" <<<"$(dpkg --print-foreign-architectures 2>/dev/null || true)"; then
                systemAddArchitecture "i386"
                systemAptUpdate
            fi
            depsPlanUmu
            if ! packagePlanConfirm "umu" \
                "Install the runtime packages for Proton (umu-launcher)?"; then
                die "The umu-launcher runtime packages were declined." \
                    "$afiExitError"
            fi
            systemAptInstall "umu" "${afiUmuPackages[@]}"
            pythonPlanBuildDeps
            ;;
    esac
}

function depsPlanWineBuild {
    local package

    for package in "${afiWineBuildPackages[@]}"; do
        packagePlanAdd "build-wine" "$package" "Wine build dependency"
    done
}

# shellcheck disable=SC2120
function depsRunBuild {
    local target="${1:-$optBuildTarget}"

    case "$target" in
        wine)
            packagePlanReset
            depsPlanWineBuild
            if ! packagePlanConfirm "build-wine" \
                "Install the Wine build dependencies?"; then
                die "The Wine build dependencies were declined." "$afiExitError"
            fi
            systemAptInstall "build-wine" "${afiWineBuildPackages[@]}"
            ;;
        proton)
            # A Proton build runs inside the SteamRT container, so there are no
            # host packages to install. The container engine is verified by
            # buildProton, which also needs the engine name for configure.sh.
            return 0
            ;;
        *)
            die "No build target selected." "$afiExitUsage"
            ;;
    esac
}

function depsRun {
    case "$commandName" in
        install)
            depsRunInstall
            ;;
        build)
            depsRunBuild
            ;;
        *)
            return 0
            ;;
    esac
}

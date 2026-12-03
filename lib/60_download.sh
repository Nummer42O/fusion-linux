# shellcheck shell=bash
# shellcheck disable=SC2154
# Constants are consumed by other modules.
# shellcheck disable=SC2034
#
# Atomic downloads and the on-disk download cache.
#

readonly afiRepoUrl="https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux/raw/branch/main"
readonly afiWinetricksUrl="https://raw.githubusercontent.com/Winetricks/winetricks/master/src/winetricks"
readonly afiFusionInstallerUrl="https://dl.appstreaming.autodesk.com/production/installers/Fusion%20Admin%20Install.exe"
readonly afiWebView2Url="https://go.microsoft.com/fwlink/?linkid=2124701"
readonly afiSiappdllUrl="$afiRepoUrl/files/extras/patched-dlls/siappdll.dll"

# Wine installs Gecko from its own share/wine/gecko/ directory before it offers a
# download dialog (dlls/appwiz.cpl/addons.c). Without Gecko the Fusion streamer's
# HTML view dies in nujsbridgepythonextension10.pyd and leaves a backtrace.txt.
readonly afiWineGeckoName="wine-gecko-2.47.4-x86_64.msi"
readonly afiWineGeckoUrl="https://dl.winehq.org/wine/wine-gecko/2.47.4/$afiWineGeckoName"
readonly afiWineGeckoSha256="e590b7d988a32d6aa4cf1d8aa3aa3d33766fdd4cf4c89c2dcc2095ecb28d066f"

# Identity Manager payload. Pinned by its UPI2 and served from Autodesk's public
# fulfilment CDN (no account, no token - same class of link as the Fusion admin
# installer). The archive holds exactly one file:
#   x64/AdskIdentityManager/AdskIdentityManager-Installer.exe
# Fusion's bundled copy exits one second after its last client, the vendor copy
# keeps five minutes, which is what makes the browser sign-in callback land.
readonly afiIdentityManagerName="pkg.identity_manager.tar.xz"
readonly afiIdentityManagerUrl="https://dds.autodesk.com/NetSWDLD/ODIS/prd/1.0/IDSDK/DA0DAFFC-6DE7-399A-9FC9-0D1456C9D809/$afiIdentityManagerName"
readonly afiIdentityManagerSha256="ee0d1f60ac0b2f9e4076ab55c70c5b344efa82ca0244dc9ffe7af9470ef6b1ef"

readonly afiAllExtensionNames="CzechlocalizationforF360,HP3DPrintersforAutodesk®Fusion®,MarkforgedforAutodesk®Fusion®,OctoPrintforAutodesk®Fusion360™,UltimakerDigitalFactoryforAutodeskFusion360™"

declare -A afiExtensionFiles=(
    ["CzechlocalizationforF360"]="Ceska_lokalizace_pro_Autodesk_Fusion.exe|https://www.cadstudio.cz/dl/Ceska_lokalizace_pro_Autodesk_Fusion_360.exe"
    ["HP3DPrintersforAutodesk®Fusion®"]="HP_3DPrinters_for_Fusion360-win64.msi|$afiRepoUrl/files/extensions/HP_3DPrinters_for_Fusion360-win64.msi"
    ["MarkforgedforAutodesk®Fusion®"]="Markforged_for_Fusion360-win64.msi|$afiRepoUrl/files/extensions/Markforged_for_Fusion360-win64.msi"
    ["OctoPrintforAutodesk®Fusion360™"]="OctoPrint_for_Fusion360-win64.msi|$afiRepoUrl/files/extensions/OctoPrint_for_Fusion360-win64.msi"
    ["UltimakerDigitalFactoryforAutodeskFusion360™"]="Ultimaker_Digital_Factory-win64.msi|$afiRepoUrl/files/extensions/Ultimaker_Digital_Factory-win64.msi"
)

function downloadHash {
    sha256sum -- "$1" 2>/dev/null | awk '{ print $1 }'
}

# Files every Proton/wine-fix installation consumes. A resumed run must verify
# them instead of trusting the recorded step state, because the work directory
# can be cleaned or rebuilt between runs.
readonly afiRequiredDownloads=(
    "winetricks"
    "FusionClientInstaller.exe"
    "MicrosoftEdgeWebView2RuntimeInstallerX64.exe"
    "siappdll.dll"
    "autodesk_fusion.svg"
)

# Asks the server for the final transfer size. Returns nothing when the server
# does not report one (chunked responses, HEAD rejected) so callers can skip the
# comparison instead of failing on missing information.
function downloadRemoteSize {
    local url="$1"

    ((optOffline == 1)) && return 0

    curl --silent --show-error --fail --location --head --max-time 25 \
        --retry 1 --retry-delay 1 -- "$url" 2>/dev/null \
        | tr -d '\r' \
        | awk 'tolower($1) == "content-length:" { size = $2 } END { if (size != "") print size }'
}

function downloadFileSize {
    stat -c '%s' "$1" 2>/dev/null || printf '0'
}

# A cached file is trusted only when it has content and still matches the size
# recorded when it was fetched.
function downloadFileIntact {
    local name="$1"
    local destDir="${2:-$afiDownloadDir}"
    local file="$destDir/$name"
    local actual
    local recorded

    [[ -s "$file" ]] || return 1

    actual="$(downloadFileSize "$file")"
    recorded="$(downloadMetaRead "$file.meta" size)"
    if [[ -n "$recorded" && "$recorded" != "$actual" ]]; then
        return 1
    fi

    return 0
}

function downloadMissingFiles {
    local name

    for name in "${afiRequiredDownloads[@]}"; do
        downloadFileIntact "$name" || printf '%s\n' "$name"
    done
}

# Step check: re-run the downloads step when a required file vanished.
function downloadCheck {
    [[ -z "$(downloadMissingFiles)" ]]
}

# Fails with an actionable message instead of letting a later step run for
# several minutes and then report a missing installer.
function downloadVerify {
    local missing
    local list

    missing="$(downloadMissingFiles)"
    [[ -n "$missing" ]] || return 0
    ((optDryRun == 1)) && return 0

    list="$(printf '%s ' "$missing")"
    die "Required downloads are missing or incomplete: ${list% }" \
        "$afiExitError" \
        "Re-run with --refresh to download them again; current download directory: $afiDownloadDir"
}

function downloadMetaRead {
    local meta="$1"
    local key="$2"

    [[ -f "$meta" ]] || return 0
    awk -v prefix="${key}=" \
        'index($0, prefix) == 1 { print substr($0, length(prefix) + 1); exit }' \
        "$meta"
}

function downloadWriteMeta {
    local file="$1"
    local url="$2"
    local hash="$3"
    local size
    local meta="$file.meta"
    local tmp="$meta.tmp.$$"

    size="$(stat -c '%s' "$file" 2>/dev/null || printf '0')"
    printf 'url=%s\nsha256=%s\nsize=%s\ndownloadedAt=%s\n' \
        "$url" "$hash" "$size" "$(date -Iseconds)" >"$tmp"
    mv -f -- "$tmp" "$meta"
}

function downloadFetch {
    local name="$1"
    local url="$2"
    local destDir="${3:-$afiDownloadDir}"
    local expected="${4:-}"
    local file="$destDir/$name"
    local meta="$file.meta"
    local part="$file.part"
    local actual=""
    local actualSize=""
    local cachedUrl=""
    local remoteSize=""

    [[ -n "$name" && -n "$url" ]] \
        || die "downloadFetch requires a name and URL." "$afiExitError"

    if ((optDryRun == 1)); then
        stateRecordArtifact "$file"
        logInfo "[dry-run] download $name from $url"
        return 0
    fi

    if [[ -f "$file" ]]; then
        actual="$(downloadHash "$file")"
        actualSize="$(downloadFileSize "$file")"

        if [[ -n "$expected" && "$actual" != "$expected" ]]; then
            if ((optOffline == 1)); then
                die "Cached file has the wrong checksum: $name" \
                    "$afiExitError" \
                    "Remove the cached file or rerun without --offline."
            fi
            logWarn "Checksum mismatch for cached $name; refreshing."
            rm -f -- "$file" "$part"
        elif ((optOffline == 1)); then
            logDebug "Using cached download: $name"
            stateRecordArtifact "$file"
            return 0
        elif ((optRefresh == 1)); then
            logInfo "Refreshing cached download: $name"
            rm -f -- "$file" "$part"
        else
            cachedUrl="$(downloadMetaRead "$meta" url)"
            if [[ -n "$cachedUrl" && "$cachedUrl" != "$url" ]]; then
                if ((optOffline == 1)); then
                    die "Cached file $name was fetched from a different URL." \
                        "$afiExitError" \
                        "Remove the cached file or rerun without --offline."
                fi
                logInfo "Source URL changed for $name; refreshing."
                rm -f -- "$file" "$part"
            else
                # Without a pinned checksum the server is the only reference for
                # completeness; a stale or truncated cache would otherwise be
                # reused silently (the Fusion installer alone is ~1.6 GB).
                remoteSize="$(downloadRemoteSize "$url")"
                if [[ -n "$remoteSize" && "$remoteSize" != "$actualSize" ]]; then
                    logWarn "Cached $name is $actualSize bytes but the server reports $remoteSize; refreshing."
                    rm -f -- "$file" "$part"
                else
                    logDebug "Using cached download: $name"
                    stateRecordArtifact "$file"
                    return 0
                fi
            fi
        fi
    fi

    if ((optOffline == 1)); then
        die "Required download is not cached: $name" \
            "$afiExitError" \
            "Run once without --offline to populate the cache."
    fi

    ensureDir "$destDir"
    logInfo "Downloading $name..."
    if ! curl --silent --show-error --fail --location --retry 3 \
        --retry-delay 2 --connect-timeout 30 --continue-at - \
        --output "$part" "$url"; then
        rm -f -- "$part"
        die "Download failed: $url" "$afiExitError"
    fi

    mv -f -- "$part" "$file"
    actual="$(downloadHash "$file")"

    if [[ -n "$expected" && "$actual" != "$expected" ]]; then
        rm -f -- "$file"
        die "Checksum mismatch for $name (expected $expected, got $actual)." \
            "$afiExitError"
    fi

    if [[ -z "$expected" ]]; then
        remoteSize="$(downloadRemoteSize "$url")"
        actualSize="$(downloadFileSize "$file")"
        if [[ -n "$remoteSize" && "$remoteSize" != "$actualSize" ]]; then
            rm -f -- "$file"
            die "Incomplete download: $name ($actualSize of $remoteSize bytes)." \
                "$afiExitError" \
                "Check the network connection and re-run the installation."
        fi
    fi

    downloadWriteMeta "$file" "$url" "$actual"
    stateRecordArtifact "$file"
    stateJournal "download" "fetched" "$name $url"
}

function downloadExtensions {
    local extensions="${optExtensions:-}"
    local names=()
    local name
    local entry
    local file
    local url

    [[ -n "$extensions" ]] || return 0
    [[ "$extensions" == "all" ]] && extensions="$afiAllExtensionNames"

    IFS=',' read -r -a names <<<"$extensions"

    for name in "${names[@]}"; do
        name="${name# }"
        name="${name% }"
        [[ -n "$name" ]] || continue

        entry="${afiExtensionFiles[$name]-}"
        if [[ -z "$entry" ]]; then
            logWarn "Unknown extension requested: $name"
            continue
        fi

        IFS='|' read -r file url <<<"$entry"
        downloadFetch "$file" "$url" "$afiDownloadDir/extensions"
    done
}

function downloadGpuAssets {
    local driver="$1"

    [[ -n "$driver" ]] || return 0

    if [[ "$driver" == "DXVK" ]]; then
        downloadFetch "DXVK.reg" \
            "$afiRepoUrl/files/setup/resource/video_driver/DXVK/DXVK.reg" \
            "$afiDownloadDir/DXVK"
    fi

    downloadFetch "NMachineSpecificOptions.xml" \
        "$afiRepoUrl/files/setup/resource/video_driver/${driver}/NMachineSpecificOptions.xml" \
        "$afiDownloadDir/${driver}"
}

function downloadRun {
    ensureDir "$afiDownloadDir"

    downloadFetch "winetricks" "$afiWinetricksUrl"
    downloadFetch "FusionClientInstaller.exe" "$afiFusionInstallerUrl"
    downloadFetch "MicrosoftEdgeWebView2RuntimeInstallerX64.exe" "$afiWebView2Url"
    downloadFetch "siappdll.dll" "$afiSiappdllUrl"

    downloadFetch "autodesk_fusion.svg" \
        "$afiRepoUrl/files/setup/resource/graphics/autodesk_fusion.svg"
    downloadFetch "Autodesk Fusion.desktop" \
        "$afiRepoUrl/files/setup/resource/.desktop/Autodesk%20Fusion.desktop"
    downloadFetch "adskidmgr-opener.desktop" \
        "$afiRepoUrl/files/setup/resource/.desktop/adskidmgr-opener.desktop"
    downloadFetch "swap_desktop_files.sh" \
        "$afiRepoUrl/files/setup/data/swap_desktop_files.sh"
    downloadFetch "autodesk_fusion_launcher.sh" \
        "$afiRepoUrl/files/setup/data/autodesk_fusion_launcher.sh"
    downloadFetch "fix-navbar-flicker.sh" \
        "$afiRepoUrl/files/setup/data/fix-navbar-flicker.sh"

    downloadExtensions
}

# shellcheck shell=bash
# shellcheck disable=SC2154
#
# Atomic downloads and the on-disk download cache.
#

readonly afiRepoUrl="https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux/raw/branch/main"
readonly afiWinetricksUrl="https://raw.githubusercontent.com/Winetricks/winetricks/master/src/winetricks"
readonly afiFusionInstallerUrl="https://dl.appstreaming.autodesk.com/production/installers/Fusion%20Admin%20Install.exe"
readonly afiWebView2Url="https://go.microsoft.com/fwlink/?linkid=2124701"
readonly afiSiappdllUrl="$afiRepoUrl/files/extras/patched-dlls/siappdll.dll"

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
    local cachedUrl=""

    [[ -n "$name" && -n "$url" ]] \
        || die "downloadFetch requires a name and URL." "$afiExitError"

    if ((optDryRun == 1)); then
        stateRecordArtifact "$file"
        logInfo "[dry-run] download $name from $url"
        return 0
    fi

    if [[ -f "$file" ]]; then
        actual="$(downloadHash "$file")"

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
                logDebug "Using cached download: $name"
                stateRecordArtifact "$file"
                return 0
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

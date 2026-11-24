# Autodesk Fusion 360 Installer — Flowcharts

Mermaid flowcharts of `autodesk_fusion_installer_x86-64.sh` (version `2.1.5-Alpha`). The nodes are
short summaries of each step; exact commands, variables and file paths are documented in
[options.md](options.md).

The script is covered by seven diagrams:

1. [Overall execution flow](#1-overall-execution-flow) — startup, validation, prerequisites and
   option dispatch.
2. [Installation pipeline](#2-installation-pipeline) — `--install`, `--install-fix` and
   `--proton=VERSION`.
3. [GPU driver and VRAM selection](#3-gpu-driver-and-vram-selection) — detail of the GPU check.
4. [Uninstall pipeline](#4-uninstall-pipeline) — `--uninstall`.
5. [Build pipelines](#5-build-pipelines) — `--build wine-fix` and `--build proton-fix`.
6. [Wine bootstrap](#6-wine-bootstrap) — detail of the Wine installation check.
7. [Download handling](#7-download-handling) — download set and file caching.

All diagrams render with GitHub, GitLab, Codeberg and the VS Code Markdown preview. If your
Markdown viewer has no Mermaid support, paste a diagram into <https://mermaid.live>.

Source: `files/setup/autodesk_fusion_installer_x86-64.sh` in
<https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux>, verified byte-identical at commit
`53b02038548f01a6e0a1fa2def0a9b545f1561c1` (2026-06-20). The separate
`files/builds/dev-branch/autodesk_fusion_installer_x86-64.sh` is a different installer and is
not described here.

## 1. Overall execution flow

```mermaid
flowchart TD
    START(["Start"]) --> INIT["Read arguments and detect paths"]
    INIT --> DEF{"Default directory requested?"}
    DEF -->|yes| DEFSET["Use the default install directory"]
    DEF -->|no| VALID
    DEFSET --> VALID{"Installation option?"}
    VALID -->|no| FULL
    VALID -->|yes| DIR{"Install directory valid?"}
    DIR -->|no| ERR1(["Abort with error"])
    DIR -->|yes| FULL{"All extensions requested?"}
    FULL -->|yes| FULLSET["Select every extension"]
    FULL -->|no| REQ
    FULLSET --> REQ["Check required commands and packages"]
    REQ --> MISSING{"Anything missing?"}
    MISSING -->|yes| INSTALLPKG["Install missing packages"]
    MISSING -->|no| ALLOK["Prerequisites satisfied"]
    INSTALLPKG --> SUPPORTED{"Distribution supported?"}
    SUPPORTED -->|no| ERR2(["Abort with error"])
    SUPPORTED -->|yes| ALLOK
    ALLOK --> FF["Check Firefox packaging"]
    FF --> OPT["Dispatch on the selected option"]
    OPT --> CASE{"Selected option"}
    CASE -->|"uninstall"| UN["Uninstall flow, diagram 4"]
    CASE -->|"install, install-fix or proton"| INS["Install flow, diagram 2"]
    CASE -->|"build"| BLD["Build flow, diagram 5"]
    CASE -->|"unknown"| ERR3(["Abort with error"])
    UN --> UNEND(["Exit"])
    INS --> INSEND(["Exit"])
    BLD --> BLDEND(["Exit"])
```

## 2. Installation pipeline

`--install`, `--install-fix` and `--proton=VERSION` share this pipeline; only the runtime and the
Wine prefix differ.

```mermaid
flowchart TD
    I0(["Install option selected"]) --> I1["Show the selected setup"]
    I1 --> I2{"Proton runtime?"}
    I2 -->|yes| I3["Prepare the Proton prefix"]
    I2 -->|no| I4{"System or patched Wine?"}
    I4 -->|no| I5(["Abort with error"])
    I4 -->|yes| I6["Prepare the default Wine prefix"]
    I3 --> P1
    I6 --> P1["Pause the GNOME unresponsive dialog"]
    P1 --> P2["Create the installation directories"]
    P2 --> C1["Check Secure Boot"]
    C1 --> C2{"Check possible?"}
    C2 -->|no| ERR(["Abort"])
    C2 -->|yes| C3["Remember the Secure Boot state"]
    C3 --> C4{"RAM below 4 GB?"}
    C4 -->|yes| C5{"Continue anyway?"}
    C4 -->|no| C6
    C5 -->|no| QUIT(["Exit"])
    C5 -->|yes| C6["Choose a GPU driver"]
    C6 --> C7{"VRAM known?"}
    C7 -->|no| ERR
    C7 -->|yes| C8{"VRAM below 1 GB?"}
    C8 -->|yes| C9{"Continue anyway?"}
    C8 -->|no| C10{"Free disk space below 10 GB?"}
    C9 -->|no| QUIT
    C9 -->|yes| C10
    C10 -->|yes| ERR
    C10 -->|no| D0["Download the required files"]
    D0 --> D1{"Proton runtime?"}
    D1 -->|yes| D2["Verify Steam and the Proton build"]
    D2 -->|"missing"| ERR
    D2 -->|"present"| D3
    D1 -->|no| D3["Ensure a suitable Wine runtime"]
    D3 --> E0["Initialise the Wine prefix"]
    E0 --> E1["Install Windows dependencies"]
    E1 --> E2["Apply Fusion registry fixes"]
    E2 --> E3["Install the WebView2 runtime"]
    E3 --> E4{"DXVK chosen?"}
    E4 -->|yes| E5["Enable DXVK"]
    E4 -->|no| E6
    E5 --> E6["Run the Fusion client installer"]
    E6 --> E7["Apply the GPU settings"]
    E7 --> F1["Fix the DLL layout"]
    F1 --> F2["Patch the SpaceMouse library"]
    F2 --> F3["Install the selected extensions"]
    F3 --> F4["Create desktop shortcuts"]
    F4 --> F5["Record the installation"]
    F5 --> F6["Restore the GNOME dialog timeout"]
    F6 --> F7["Open the contributors page"]
    F7 --> F8["Launch Fusion"]
    F8 --> F9(["Exit"])
```

## 3. GPU driver and VRAM selection

```mermaid
flowchart TD
    G0(["Choose a GPU driver"]) --> G1{"PCI information available?"}
    G1 -->|yes| G2["Identify the vendor from PCI devices"]
    G1 -->|no| G3{"OpenGL information available?"}
    G3 -->|yes| G4["Identify the vendor from OpenGL"]
    G3 -->|no| G5["Vendor unknown"]
    G2 --> G6{"Detected vendor"}
    G4 --> G6
    G5 --> G6
    G6 -->|"NVIDIA"| G7["Mark NVIDIA"]
    G6 -->|"AMD"| G8["Mark AMD"]
    G6 -->|"Intel or unknown"| G9["Resolve during the OpenGL check"]
    G7 --> G10
    G8 --> G10
    G9 --> G10{"Secure Boot off?"}
    G10 -->|yes| G11["Query the NVIDIA driver and VRAM"]
    G10 -->|no| G12
    G11 --> G12{"NVIDIA found?"}
    G12 -->|no| G13["Query the OpenGL vendor and VRAM"]
    G12 -->|yes| G14
    G13 --> G14{"Older NVIDIA card?"}
    G14 -->|yes| G15["Note compatibility mode"]
    G14 -->|no| G16
    G15 --> G16{"Secure Boot with NVIDIA,<br/>or compatibility mode?"}
    G16 -->|yes| G17["Use OpenGL"]
    G16 -->|no| G18{"NVIDIA plus another GPU?"}
    G18 -->|yes| G19["Ask which GPU to use"]
    G19 -->|"NVIDIA"| G20["Use DXVK"]
    G19 -->|"other GPU"| G21["Use OpenGL"]
    G18 -->|no| G22{"NVIDIA only?"}
    G22 -->|yes| G20
    G22 -->|no| G24{"AMD only?"}
    G24 -->|yes| G25["Detect integrated or discrete<br/>use DXVK"]
    G24 -->|no| G26{"Intel only?"}
    G26 -->|yes| G21
    G26 -->|no| G28["No GPU detected"]
    G17 --> G29
    G20 --> G29
    G21 --> G29
    G25 --> G29
    G28 --> G29["Determine the screen resolution"]
    G29 --> G30(["Return to the install flow"])
```

Notes:

- AMD GPUs always use DXVK, so the integrated/discrete detection only changes the message.
- With Secure Boot enabled and an NVIDIA GPU, the driver/VRAM query is skipped. The VRAM value can
  stay unknown, in which case the installation is aborted.
- If no GPU is detected, the VRAM is treated as too small and the user is asked to continue.

## 4. Uninstall pipeline

```mermaid
flowchart TD
    U0(["Uninstall option"]) --> U1["Load the known installations"]
    U1 --> U2{"List available?"}
    U2 -->|no| ERR(["Abort with error"])
    U2 -->|yes| U3["Sort and de-duplicate the paths"]
    U3 --> U4{"Any entries?"}
    U4 -->|no| ERR
    U4 -->|yes| U5{"Path supplied?"}
    U5 -->|yes| U6{"Path known?"}
    U6 -->|yes| U7["Pre-select the installation"]
    U6 -->|no| U8["Warn and ignore the path"]
    U5 -->|no| U9
    U8 --> U9{"Installation selected?"}
    U7 --> U9
    U9 -->|no| U10["Show the menu and read the selection"]
    U10 --> U11{"Cancelled?"}
    U11 -->|yes| QUIT(["Exit"])
    U11 -->|no| U12{"Selection valid?"}
    U12 -->|no| ERR
    U12 -->|yes| U13["Remember the selection"]
    U9 -->|yes| U13
    U13 --> U14{"Directory still exists?"}
    U14 -->|no| U15["Remove the stale record and abort"]
    U14 -->|yes| U16{"Confirm removal?"}
    U16 -->|no| QUIT
    U16 -->|yes| U17{"Removal scope"}
    U17 -->|"whole installation"| U18["Delete the installation directory"]
    U18 --> U19["Delete the desktop entries"]
    U19 --> U20{"Entries found?"}
    U20 -->|no| ERR
    U20 -->|yes| U21["Remove the installation record"]
    U21 --> U22(["Exit"])
    U17 -->|"single Wine prefix"| U23{"Wine prefixes exist?"}
    U23 -->|no| ERR
    U23 -->|yes| U24["List the Wine prefixes and read the selection"]
    U24 --> U25{"Cancelled?"}
    U25 -->|yes| QUIT
    U25 -->|no| U26{"Selection valid?"}
    U26 -->|no| ERR
    U26 -->|yes| U27["Delete the selected Wine prefix"]
    U27 --> U22
    U17 -->|"invalid"| ERR
```

Note: the whole-installation branch deletes the directory before the desktop entries are
removed, so a missing entry produces an error after the directory is already gone.

## 5. Build pipelines

```mermaid
flowchart TD
    B0(["Build option"]) --> B1["Ensure Wine is installed"]
    B1 --> B2{"Build target"}
    B2 -->|"wine-fix"| W1["Build patched Wine"]
    B2 -->|"proton-fix"| P1["Build patched Proton"]
    B2 -->|"other"| FAIL(["Abort with error"])
    W1 --> W2["Clear the previous build"]
    W2 --> W3["Download the window fix patch"]
    W3 --> W4{"Patch downloaded?"}
    W4 -->|no| FAIL
    W4 -->|yes| W5{"Source available?"}
    W5 -->|no| W6["Fetch the Wine source"]
    W5 -->|yes| W7["Apply the patch"]
    W6 --> W7
    W7 --> W8{"Patch state"}
    W8 -->|"applies"| W9["Patch the source"]
    W8 -->|"already applied"| W10["Continue without patching"]
    W8 -->|"does not match"| FAIL
    W9 --> W11["Configure and compile"]
    W10 --> W11
    W11 --> W12["Install the patched Wine"]
    W12 --> W13["Offer to delete the source"]
    W13 --> W14(["Exit"])
    P1 --> P2["Download the window fix patch"]
    P2 --> P3{"Patch downloaded?"}
    P3 -->|no| FAIL
    P3 -->|yes| P4{"Source available?"}
    P4 -->|no| P5["Fetch the Proton source"]
    P4 -->|yes| P6["Prepare the patch"]
    P5 --> P6
    P6 --> P7{"Patch state"}
    P7 -->|"applies"| P8["Patch the source"]
    P7 -->|"already applied"| P9["Continue without patching"]
    P7 -->|"does not match"| FAIL
    P8 --> P10["Compile Proton"]
    P9 --> P10
    P10 --> P11{"Steam tools directory exists?"}
    P11 -->|yes| P12["Install the Proton build"]
    P11 -->|no| P13["Keep the build and warn"]
    P12 --> P14["Offer cleanup"]
    P13 --> P14
    P14 --> P15(["Exit"])
```

## 6. Wine bootstrap

```mermaid
flowchart TD
    V0(["Ensure a Wine runtime"]) --> V1{"Wine installed?"}
    V1 -->|no| V2["Wine missing or too old"]
    V1 -->|yes| V3["Read the Wine version"]
    V3 --> V4{"Version new enough?"}
    V4 -->|yes| V7(["Return to the caller"])
    V4 -->|no| V2
    V2 --> V8["Identify the distribution"]
    V8 --> V9{"Distribution family"}
    V9 -->|"Arch family"| A1["Install the current Wine packages"]
    V9 -->|"Debian"| A2["Install WineHQ staging"]
    V9 -->|"Ubuntu family"| A3["Install WineHQ staging"]
    V9 -->|"Fedora or Nobara"| A4["Choose a Wine repository and install"]
    V9 -->|"Fedora Rawhide"| A5["Use the community Wine repository"]
    V9 -->|"Gentoo"| A6["Install Wine from the distribution"]
    V9 -->|"openSUSE"| A7["Use the community Wine repository"]
    V9 -->|"Red Hat family"| A8["Build Wine from source"]
    V9 -->|"Solus"| A9["Install WineHQ staging"]
    V9 -->|"Void Linux"| A10["Install Wine from the distribution"]
    V9 -->|"NixOS"| A11["Install Wine with Nix"]
    V9 -->|"other"| A12["Warn and continue"]
    A1 --> V7
    A2 --> V7
    A3 --> V7
    A4 --> V7
    A5 --> V7
    A6 --> V7
    A7 --> V7
    A8 --> V7
    A9 --> V7
    A10 --> V7
    A11 --> V7
    A12 --> V7
```

Note: the install and build flows use custom Wine or Proton builds, but this check still runs
first and installs or upgrades the system Wine when needed.

## 7. Download handling

The installer fetches only what the selected setup needs:

```mermaid
flowchart TD
    DL0(["Prepare downloads"]) --> DL1{"Patched Wine needed?"}
    DL1 -->|yes| DL2["Fetch the prebuilt Wine runtime"]
    DL1 -->|no| DL3
    DL2 --> DL3{"Patched Proton needed?"}
    DL3 -->|yes| DL4["Fetch the prebuilt Proton runtime"]
    DL3 -->|no| DL5
    DL4 --> DL5["Fetch winetricks, Fusion and WebView2"]
    DL5 --> DL6{"All extensions requested?"}
    DL6 -->|yes| DL7["Fetch the extension packages"]
    DL6 -->|no| DL8
    DL7 --> DL8["Fetch the SpaceMouse patch, GPU settings,<br/>icons, shortcuts and helper scripts"]
    DL8 --> DL9(["Return to the install flow"])
```

Each file is cached for seven days:

```mermaid
flowchart TD
    C0(["Download one file"]) --> C1{"File present?"}
    C1 -->|no| C2["Download the file"]
    C1 -->|yes| C3{"Older than seven days?"}
    C3 -->|no| C4["Keep the cached file"]
    C3 -->|yes| C5["Download the file again"]
    C2 --> C6(["Return"])
    C4 --> C6
    C5 --> C6
```

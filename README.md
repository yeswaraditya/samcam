# SamCam

Revive discontinued Samsung Smart TV webcams on a Mac. Download and open the app. No compile step.

- [Download SamCam 1.1.0 for Mac (zip)](https://github.com/yeswaraditya/samcam/releases/download/v1.1.0/SamCam-1.1.0.zip)
- [Disk image](https://github.com/yeswaraditya/samcam/releases/download/v1.1.0/SamCam-1.1.0.dmg)

Unzip, open `SamCam.app`, plug in the camera, and choose **Load Firmware Now**. Then use **Open Camera Preview** and zoom from `1.0x` to `4.0x`.

Works with **VG-STC2000**, **VG-STC3000**, **VG-STC4000**, and **VG-STC5000**.

## Why?
Samsung Smart TV webcams ship with **no onboard firmware**—the TV uploads firmware into the camera's RAM every time it connects. On macOS, a freshly plugged-in camera enumerates in bootloader mode and outputs zero video frames until the firmware is loaded.

SamCam wraps [`samsung-tvcam-fwloader`](https://github.com/ondrej-zary/samsung-tvcam-fwloader) in a native Swift menu-bar app with:
- **Live status icon** in your macOS menu bar (*Ready*, *Needs Firmware*, or *Not Connected*)
- **Live Camera Preview & Zoom In (`1.0x` to `4.0x`)** with a `+` button, smooth zoom slider, trackpad pinch/scroll zoom-in, and **Reset** (`1.0x`)
- **One-click firmware upload** (`Load Firmware Now`)
- **Auto-Load toggle** backed by a generated `LaunchAgent`
- **Quick launch** for Photo Booth

## Supported Cameras
Vendor ID is Samsung `04e8` (`1256` decimal in `ioreg`). After firmware loads, each camera re-enumerates with a new product ID.

| Model | USB ID (needs firmware) | USB ID (ready) | Firmware |
|-------|-------------------------|----------------|----------|
| VG-STC2000 | `04e8:2059` | `04e8:205a` | `raptor_firmware.img` |
| VG-STC3000 | `04e8:205c` | `04e8:205d` | `FalconFW.bin` |
| VG-STC4000 | `04e8:2061` | `04e8:2062` | `FalconPlus_FW.bin` |
| VG-STC5000 | `04e8:2065` | `04e8:2066` | `Heron_Ext_FW.bin` |

## Firmware loader
SamCam runs `samsung_tvcam_fwload -a`. The loader is built from this repository and installed with the app. Resolution order:

1. `SAMCAM_FWLOADER` or `SAMSUNG_TVCAM_FWLOADER`
2. The copy inside `SamCam.app/Contents/MacOS/`
3. Homebrew prefix (`$(brew --prefix)/bin`)
4. `PATH`

Firmware images are resolved from `SAMSUNG_TVCAM_FW_DIR`, the app bundle, or `$(brew --prefix)/share/samcam/firmware`.

The firmware binaries themselves are Samsung-owned and are **not** stored in this repository. `scripts/fetch-firmware.sh` downloads them from the upstream loader repo and checks SHA-256.

## Auto-Load
**Auto-Load on Plug-in** writes `~/Library/LaunchAgents/com.local.samsung-tvcam-fwloader.plist` (creating the directory if needed). The agent runs the resolved loader every few seconds so a newly plugged camera gets firmware again. Turning the toggle off unloads the agent and removes the plist.

## Build Locally
```bash
brew install libusb pkg-config
chmod +x scripts/*.sh
./scripts/fetch-firmware.sh
./scripts/build.sh
open dist/SamCam.app
```

Optional overrides:

```bash
export SAMCAM_FWLOADER=/path/to/samsung_tvcam_fwload
export SAMSUNG_TVCAM_FW_DIR=/path/to/firmware
```

## Install via Release
Download `SamCam-1.1.0.zip` from the [GitHub Releases](https://github.com/yeswaraditya/samcam/releases) page, unzip it, and open `SamCam.app`.

## Homebrew
Until a release tag includes these install steps, install from `main`:

```bash
brew install --HEAD ./Formula/samcam.rb
open "$(brew --prefix)/opt/samcam/SamCam.app"
```

## Credits
Firmware loader protocol and C utility by **Ondrej Zary**: [ondrej-zary/samsung-tvcam-fwloader](https://github.com/ondrej-zary/samsung-tvcam-fwloader).

## License
GPL-3.0. Samsung firmware images remain the property of Samsung Electronics.

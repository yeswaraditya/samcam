# SamCam

Revive discontinued Samsung Smart TV webcams on a Mac. Download and open the app. No compile step.

- [Download SamCam 1.1.0 for Mac (zip)](https://github.com/yeswaraditya/samcam/releases/download/v1.1.0/SamCam-1.1.0.zip)
- [Disk image](https://github.com/yeswaraditya/samcam/releases/download/v1.1.0/SamCam-1.1.0.dmg)

Unzip, open `SamCam.app`, plug in the camera, and choose **Load Firmware Now**. Then use **Open Camera Preview** and zoom from `1.0x` to `4.0x`.

Works with **VG-STC2000**, **VG-STC3000**, **VG-STC4000**, and **VG-STC5000**.

## Why?
Samsung Smart TV webcams ship with **no onboard firmware**—the TV uploads firmware into the camera's RAM every time it connects. On macOS, the camera shows up as `USB2.0 UVC HQ WebCam` (`04e8:2061`) but outputs zero video frames until the firmware is loaded.

SamCam wraps the open-source [`samsung-tvcam-fwloader`](https://github.com/ondrej-zary/samsung-tvcam-fwloader) in a native Swift menu-bar app with:
- **Live status icon** in your macOS menu bar (*Ready*, *Needs Firmware*, or *Not Connected*)
- **Live Camera Preview & Zoom In (`1.0x` to `4.0x`)** with a `+` button, smooth zoom slider, trackpad pinch/scroll zoom-in, and **Reset** (`1.0x`)
- **One-click firmware upload** (`Load Firmware Now`)
- **Auto-Load toggle** backed by a lightweight `LaunchAgent`
- **Quick launch** for Photo Booth

## Supported Cameras
| Model | USB ID (Uninit) | Firmware |
|-------|----------------|----------|
| VG-STC2000 | `04e8:2059` | `raptor_firmware.img` |
| VG-STC3000 | `04e8:205c` | `FalconFW.bin` |
| VG-STC4000 | `04e8:2061` | `FalconPlus_FW.bin` |
| VG-STC5000 | `04e8:2065` | `Heron_Ext_FW.bin` |

## Build Locally
```bash
brew install libusb
chmod +x scripts/build.sh
./scripts/build.sh
open dist/SamCam.app
```

## Install via Release
Download `SamCam-1.1.0.zip` from the [GitHub Releases](https://github.com/yeswaraditya/samcam/releases) page, unzip it, and open `SamCam.app`.

## Credits
Firmware loader protocol and C utility by **Ondrej Zary**: [ondrej-zary/samsung-tvcam-fwloader](https://github.com/ondrej-zary/samsung-tvcam-fwloader).

## License
GPL-3.0

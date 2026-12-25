#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT}"

APP_NAME="SamCam"
BUNDLE_DIR="dist/${APP_NAME}.app"
CONTENTS_DIR="${BUNDLE_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
LOADER_NAME="samsung_tvcam_fwload"

rm -rf "${BUNDLE_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}/firmware" dist

if ! command -v swiftc >/dev/null 2>&1; then
  echo "swiftc is required to build ${APP_NAME}.app" >&2
  exit 1
fi

swiftc -O -framework Cocoa -framework AVFoundation -framework CoreMedia -framework QuartzCore Sources/main.swift -o "${MACOS_DIR}/${APP_NAME}"

if ! command -v pkg-config >/dev/null 2>&1 || ! pkg-config --exists libusb-1.0; then
  echo "libusb-1.0 is required to build ${LOADER_NAME} (brew install libusb pkg-config)" >&2
  exit 1
fi

cc -O2 -Wall -Wextra -std=c99 \
  Sources/samsung_tvcam_fwload.c \
  -o "${MACOS_DIR}/${LOADER_NAME}" \
  $(pkg-config --cflags --libs libusb-1.0)

# Keep a copy next to the app for PATH/manual use.
cp "${MACOS_DIR}/${LOADER_NAME}" "dist/${LOADER_NAME}"

if [[ -d firmware ]]; then
  cp firmware/* "${RESOURCES_DIR}/firmware/" 2>/dev/null || true
fi

cat << 'PLIST' > "${CONTENTS_DIR}/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>SamCam</string>
  <key>CFBundleIdentifier</key>
  <string>com.eswaraditya.samcam</string>
  <key>CFBundleName</key>
  <string>SamCam</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.1.0</string>
  <key>CFBundleVersion</key>
  <string>1.1.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSCameraUsageDescription</key>
  <string>SamCam displays a live preview with zoom controls for your connected Samsung TV webcam.</string>
</dict>
</plist>
PLIST

echo "Built ${BUNDLE_DIR}"
echo "Firmware loader: ${MACOS_DIR}/${LOADER_NAME}"
if [[ ! -f "${RESOURCES_DIR}/firmware/FalconPlus_FW.bin" ]]; then
  echo "Firmware images are missing. Run ./scripts/fetch-firmware.sh and rebuild, or set SAMSUNG_TVCAM_FW_DIR."
fi

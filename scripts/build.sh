#!/bin/bash
set -euo pipefail

APP_NAME="SamCam"
BUNDLE_DIR="dist/${APP_NAME}.app"
CONTENTS_DIR="${BUNDLE_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"

rm -rf "${BUNDLE_DIR}"
mkdir -p "${MACOS_DIR}"

swiftc -O -framework Cocoa -framework AVFoundation -framework CoreMedia -framework QuartzCore Sources/main.swift -o "${MACOS_DIR}/${APP_NAME}"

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

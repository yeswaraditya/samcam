#!/bin/bash
# Environment-level checks that do not require macOS or a camera.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT}"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

echo "== source checks =="
grep -q 'OpenBot/Agents' Sources/main.swift && fail "hardcoded personal loader path is still present"
grep -q 'samsung_tvcam_fwload_local -a' Sources/main.swift && fail "app still invokes the local-only loader binary"
grep -q '0x2059' Sources/main.swift || fail "VG-STC2000 bootloader ID missing"
grep -q '0x205a' Sources/main.swift || fail "VG-STC2000 ready ID missing"
grep -q '0x205c' Sources/main.swift || fail "VG-STC3000 bootloader ID missing"
grep -q '0x205d' Sources/main.swift || fail "VG-STC3000 ready ID missing"
grep -q '0x2061' Sources/main.swift || fail "VG-STC4000 bootloader ID missing"
grep -q '0x2062' Sources/main.swift || fail "VG-STC4000 ready ID missing"
grep -q '0x2065' Sources/main.swift || fail "VG-STC5000 bootloader ID missing"
grep -q '0x2066' Sources/main.swift || fail "VG-STC5000 ready ID missing"
grep -q 'createDirectory' Sources/main.swift || fail "LaunchAgent directory creation missing"
grep -q 'SAMCAM_FWLOADER' Sources/main.swift || fail "loader env override missing"
echo "OK source checks"

echo "== shell syntax =="
bash -n scripts/build.sh
bash -n scripts/fetch-firmware.sh
bash -n scripts/test.sh
echo "OK shell syntax"

echo "== firmware loader build =="
if ! pkg-config --exists libusb-1.0; then
  fail "libusb-1.0 pkg-config metadata is missing"
fi
tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT
cc -O2 -Wall -Wextra -std=c99 Sources/samsung_tvcam_fwload.c -o "${tmpdir}/samsung_tvcam_fwload" $(pkg-config --cflags --libs libusb-1.0)
echo "OK compiled samsung_tvcam_fwload"

echo "== firmware loader usage =="
if "${tmpdir}/samsung_tvcam_fwload" >/dev/null 2>"${tmpdir}/usage.txt"; then
  fail "loader should exit non-zero with no arguments"
fi
grep -q -- '-a' "${tmpdir}/usage.txt" || fail "usage text missing -a"
echo "OK loader usage"

echo "== firmware checksums (optional if images were fetched) =="
if [[ -d firmware ]]; then
  ./scripts/fetch-firmware.sh
else
  echo "firmware/ not present; skip fetch (run ./scripts/fetch-firmware.sh to download)"
fi

echo "== formula / README mentions =="
grep -q 'samsung_tvcam_fwload' Formula/samcam.rb || fail "formula does not install the loader"
grep -q 'samcam/firmware' Formula/samcam.rb || fail "formula does not install firmware"
grep -q '04e8:205d' README.md || fail "README missing VG-STC3000 ready ID"
echo "OK docs"

if command -v swiftc >/dev/null 2>&1; then
  echo "== swift build =="
  ./scripts/build.sh
  echo "OK swift build"
else
  echo "swiftc not available; skipped SamCam.app build"
fi

echo "All available checks passed."

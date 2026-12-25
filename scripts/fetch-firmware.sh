#!/bin/bash
# Fetch Samsung TV camera firmware images from the upstream loader repository.
# Firmware binaries are owned by Samsung Electronics and are not stored in this repo.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${SAMSUNG_TVCAM_FW_DIR:-$ROOT/firmware}"
COMMIT="31588de7a27bfa670df82adeed568b47af6466ef"
BASE="https://raw.githubusercontent.com/ondrej-zary/samsung-tvcam-fwloader/${COMMIT}"

mkdir -p "${DEST}"

checksum() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    sha256sum "$1" | awk '{print $1}'
  fi
}

fetch_one() {
  local name="$1"
  local expected="$2"
  local dest="${DEST}/${name}"
  if [[ -f "${dest}" ]]; then
    local actual
    actual="$(checksum "${dest}")"
    if [[ "${actual}" == "${expected}" ]]; then
      echo "OK ${name}"
      return
    fi
  fi
  echo "Downloading ${name}..."
  curl -fsSL -o "${dest}" "${BASE}/${name}"
  local actual
  actual="$(checksum "${dest}")"
  if [[ "${actual}" != "${expected}" ]]; then
    echo "Checksum mismatch for ${name}" >&2
    echo "  expected ${expected}" >&2
    echo "  actual   ${actual}" >&2
    rm -f "${dest}"
    exit 1
  fi
  echo "OK ${name}"
}

fetch_one "raptor_firmware.img" "87577a22b9438c7487b6813be4c13a2e7102423cd0ad095097947d788ee4bdae"
fetch_one "FalconFW.bin" "df71a001ec9045d9115b482f76cffe5e30dfac5fe26e7ef8a2bd25854af20b84"
fetch_one "FalconPlus_FW.bin" "99292466b297d6c0da80e873b7df3a622885647af42e9a8ae2a62a897ff59722"
fetch_one "Heron_Ext_FW.bin" "6d4419d7d055ae8db5e669d1a12c52cd762ba76c3069a753a1c08070f8a76c3c"

echo "Firmware images are in ${DEST}"

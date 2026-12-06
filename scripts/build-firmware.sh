#!/usr/bin/env bash
# Build the XIAO ESP32C6 OpenThread RCP firmware in Espressif's pinned
# ESP-IDF container, so the result does not depend on any local ESP-IDF.
# Output: firmware/ot-rcp-xiao-c6/build/ (bootloader, partition table, app)
# plus a single merged image build/ot-rcp-xiao-c6-merged.bin for 0x0.
set -euo pipefail

IDF_IMAGE="${IDF_IMAGE:-docker.io/espressif/idf:v6.1.1}"
ENGINE="${ENGINE:-$(command -v podman || command -v docker)}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PROJ=/project/firmware/ot-rcp-xiao-c6

"$ENGINE" run --rm \
  -v "$REPO":/project:Z \
  -w "$PROJ" \
  -e HOME=/tmp \
  --userns=keep-id \
  "$IDF_IMAGE" \
  bash -c 'set -e
    rm -f sdkconfig
    idf.py -B build build
    cd build
    esptool --chip esp32c6 merge-bin -o ot-rcp-xiao-c6-merged.bin @flash_args
    sha256sum ot-rcp-xiao-c6-merged.bin
    echo "IDF: $(git -C "$IDF_PATH" describe --tags)"'

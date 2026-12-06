#!/usr/bin/env bash
# Build the XIAO ESP32C6 OpenThread RCP firmware in Espressif's pinned
# ESP-IDF container, so the result does not depend on any local ESP-IDF.
# Output: firmware/ot-rcp-xiao-c6/$BUILD_DIR/ (bootloader, partition table, app)
# plus a single merged image build/ot-rcp-xiao-c6-merged.bin for 0x0.
set -euo pipefail

IDF_IMAGE="${IDF_IMAGE:-docker.io/espressif/idf:v6.1.1}"
ENGINE="${ENGINE:-$(command -v podman || command -v docker)}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
# Optional extra sdkconfig fragment (e.g. a diagnostics antenna variant),
# given relative to firmware/ot-rcp-xiao-c6/. BUILD_DIR defaults to build.
EXTRA_DEFAULTS="${EXTRA_DEFAULTS:-}"
BUILD_DIR="${BUILD_DIR:-build}"
PROJ=/project/firmware/ot-rcp-xiao-c6

"$ENGINE" run --rm \
  -v "$REPO":/project:Z \
  -w "$PROJ" \
  -e HOME=/tmp \
  -e EXTRA_DEFAULTS="$EXTRA_DEFAULTS" \
  -e BUILD_DIR="$BUILD_DIR" \
  --userns=keep-id \
  "$IDF_IMAGE" \
  bash -c 'set -e
    DEFAULTS="sdkconfig.defaults${EXTRA_DEFAULTS:+;$EXTRA_DEFAULTS}"
    idf.py -B "$BUILD_DIR" -D SDKCONFIG="$BUILD_DIR/sdkconfig" -D SDKCONFIG_DEFAULTS="$DEFAULTS" build
    cd "$BUILD_DIR"
    esptool --chip esp32c6 merge-bin -o ot-rcp-xiao-c6-merged.bin @flash_args
    sha256sum ot-rcp-xiao-c6-merged.bin
    echo "IDF: $(git -C "$IDF_PATH" describe --tags)"'

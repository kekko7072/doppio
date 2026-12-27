#!/usr/bin/env bash
# Joins bootloader, partition table and firmware into one file to write at address 0. Needs esptool.
# image.sh <folder with doppio-dongle, bootloader.bin and partition-table.bin> <output.bin>
set -euo pipefail
app=$(mktemp)
trap 'rm -f "$app"' EXIT
esptool --chip esp32s3 elf2image --flash-mode dio --flash-size 8MB -o "$app" "$1/doppio-dongle"
esptool --chip esp32s3 merge-bin ${PAD:+--pad-to-size "$PAD"} -o "$2" \
  0x0 "$1/bootloader.bin" 0x8000 "$1/partition-table.bin" 0x10000 "$app"

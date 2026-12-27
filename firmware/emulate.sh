#!/usr/bin/env bash
# Runs firmware built with `--features emulator` on Espressif's emulated ESP32-S3, and tests its
# MCP server. Needs esptool, node and Espressif's qemu-system-xtensa.
# emulate.sh <folder with doppio-dongle, bootloader.bin and partition-table.bin>
set -euo pipefail
dir=$(cd "$1" && pwd)
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'kill "${qemu:-}" 2>/dev/null || true; rm -rf "$work"' EXIT

esptool --chip esp32s3 elf2image --flash-mode dio --flash-size 8MB -o "$work/app.bin" "$dir/doppio-dongle"
esptool --chip esp32s3 merge-bin --pad-to-size 8MB -o "$work/flash.bin" \
  0x0 "$dir/bootloader.bin" 0x8000 "$dir/partition-table.bin" 0x10000 "$work/app.bin"

qemu-system-xtensa -M esp32s3 -nographic -no-reboot \
  -drive "file=$work/flash.bin,if=mtd,format=raw" \
  -global driver=timer.esp32s3.timg,property=wdt_disable,value=true \
  -nic user,model=open_eth,hostfwd=tcp:127.0.0.1:8766-:80 < /dev/null > "$work/log" 2>&1 &
qemu=$!
if node "$root/mcp/check-dongle.js" http://127.0.0.1:8766/mcp emulator; then ok=0; else ok=1; fi
echo "---- Chip log"
tail -40 "$work/log"
if grep -qi "guru meditation\|panicked\|stack overflow" "$work/log"; then ok=1; fi
exit $ok

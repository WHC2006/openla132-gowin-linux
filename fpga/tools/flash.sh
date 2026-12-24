#!/bin/bash
# Flash the ACG720 (GW5AT-138B) bitstream over USB (SRAM download).
# Usage: ./flash.sh [path/to/project.fs]
# The bitstream is not committed; build it first with ./tools/build_fpga.sh.
set -e
cd "$(dirname "$0")/.."
FS="${1:-impl/pnr/project.fs}"
[ -f "$FS" ] || { echo "bitstream not found: $FS; run ./tools/build_fpga.sh first" >&2; exit 1; }
FS="$(cd "$(dirname "$FS")" && pwd)/$(basename "$FS")"
programmer_cli -d GW5AT-138B --fsFile "$FS" -r 2

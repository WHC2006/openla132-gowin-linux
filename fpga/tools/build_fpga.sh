#!/bin/bash
# Build the ACG720 FPGA bitstream with Gowin EDA (gw_sh must be in PATH).
set -e
cd "$(dirname "$0")/.."
gw_sh build.tcl
echo "bitstream: $(pwd)/impl/pnr/project.fs"

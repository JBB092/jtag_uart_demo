#!/usr/bin/env bash
# Creates and generates the Platform Designer system (jtag_uart_sys).
#
#   1. qsys-script runs quartus/qsys/jtag_uart_sys.tcl and writes
#      build/qsys/jtag_uart_sys.qsys
#   2. qsys-generate writes the synthesis files to
#      build/qsys/jtag_uart_sys/synthesis/ (jtag_uart_sys.qip for Quartus)
#
# The Quartus tools are taken from PATH, from $QUARTUS_ROOTDIR, or from the
# folder of quartus_sh.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TCL_SCRIPT="$REPO_ROOT/quartus/qsys/jtag_uart_sys.tcl"
OUT_DIR="$REPO_ROOT/build/qsys"
SYSTEM="jtag_uart_sys"
FAMILY="Cyclone V"
PART="5CSXFC6D6F31C6"

find_tool() {
    local name="$1"
    local root=""

    if command -v "$name" >/dev/null 2>&1; then
        command -v "$name"
        return
    fi
    if [[ -n "${QUARTUS_ROOTDIR:-}" ]]; then
        root="$QUARTUS_ROOTDIR"
    elif command -v quartus_sh >/dev/null 2>&1; then
        # quartus_sh is in <quartus>/bin
        root="$(dirname "$(dirname "$(readlink -f "$(command -v quartus_sh)")")")"
    fi
    if [[ -n "$root" && -x "$root/sopc_builder/bin/$name" ]]; then
        echo "$root/sopc_builder/bin/$name"
        return
    fi

    echo "error: $name not found." >&2
    echo "Add <quartus>/sopc_builder/bin to PATH or set QUARTUS_ROOTDIR=<quartus>." >&2
    exit 1
}

QSYS_SCRIPT="$(find_tool qsys-script)"
QSYS_GENERATE="$(find_tool qsys-generate)"

echo "qsys-script:   $QSYS_SCRIPT"
echo "qsys-generate: $QSYS_GENERATE"

mkdir -p "$OUT_DIR"
cd "$OUT_DIR"

echo "== Creating $SYSTEM.qsys"
"$QSYS_SCRIPT" --script="$TCL_SCRIPT"

echo "== Generating $SYSTEM"
"$QSYS_GENERATE" "$SYSTEM.qsys" \
    --synthesis=VERILOG \
    --output-directory="$OUT_DIR/$SYSTEM" \
    --family="$FAMILY" \
    --part="$PART"

TOP_FILE="$OUT_DIR/$SYSTEM/synthesis/$SYSTEM.v"
echo "== Ports of $SYSTEM ($TOP_FILE)"
grep -E '^\s*(input|output)' "$TOP_FILE" || true
echo "== Quartus file: $OUT_DIR/$SYSTEM/synthesis/$SYSTEM.qip"

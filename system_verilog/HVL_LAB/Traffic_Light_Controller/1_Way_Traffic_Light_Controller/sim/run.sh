#!/bin/bash

# Ensure script executes inside the sim/ directory
cd "$(dirname "$0")" || exit 1

# Clean previous simulation artifacts
rm -rf xsim.dir *.jou *.log *.pb

clear

echo "===================================="
echo "       Verification Project"
echo "===================================="
echo

# Determine TB files
if [ $# -eq 0 ]; then
    echo "Using all testbench files."
    TB_FILES="../tb/*.sv"
else
    TB_FILE="../tb/$1"

    # Add .sv automatically if omitted
    [[ "$TB_FILE" != *.sv ]] && TB_FILE="${TB_FILE}.sv"

    if [ ! -f "$TB_FILE" ]; then
        echo "Error: Testbench file '$TB_FILE' not found."
        exit 1
    fi

    echo "Using testbench: $(basename "$TB_FILE")"
    TB_FILES="$TB_FILE"
fi

# Auto-detect top module from target TB file (defaults to tb_top)
TARGET_TB="${TB_FILE:-../tb/tb_top.sv}"
TOP=$(grep -E '^[[:space:]]*module[[:space:]]+' "$TARGET_TB" 2>/dev/null | tail -n1 | awk '{print $2}' | sed 's/[#(;].*//')
TOP=${TOP:-tb_top}

echo "Top Module: $TOP"
echo
echo "[1/3] Compiling..."

xvlog -sv ../rtl/*.sv $TB_FILES

if [ $? -ne 0 ]; then
    echo
    echo "Compilation Failed!"
    exit 1
fi

echo
echo "[2/3] Elaborating..."

xelab "$TOP" -s sim

if [ $? -ne 0 ]; then
    echo
    echo "Elaboration Failed!"
    exit 1
fi

echo
echo "[3/3] Running Simulation..."
echo

xsim sim -runall

echo
echo "===================================="
echo " Simulation Finished Successfully"
echo "===================================="

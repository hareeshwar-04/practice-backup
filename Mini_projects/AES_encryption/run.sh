#!/bin/bash

mkdir -p build
cd build || exit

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
    TB_FILES="../tb/tb_sbox.sv"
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

xelab tb_sbox -s sim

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
#!/bin/bash

# Ensure script executes inside the sim/ directory
cd "$(dirname "$0")" || exit 1

# Clean previous simulation artifacts
rm -rf xsim.dir *.jou *.log *.pb *.vcd *.wdb

clear

echo "================================================="
echo " Pipelined Digital FIR Filter Simulation (XSim)"
echo "================================================="
echo

echo "[1/3] Compiling..."
xvlog -sv ../rtl/*.sv ../tb/*.sv

if [ $? -ne 0 ]; then
    echo
    echo "Compilation Failed!"
    exit 1
fi

echo
echo "[2/3] Elaborating..."
xelab tb_top -s sim -debug typical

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
echo "================================================="
echo "       Simulation Finished Successfully"
echo "================================================="

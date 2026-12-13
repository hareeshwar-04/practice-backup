#!/bin/bash

if [ $# -ne 1 ]; then
    echo "Usage:"
    echo "    ./run.sh <source_file.sv>"
    exit 1
fi

FILE="$1"

if [ ! -f "src/$FILE" ]; then
    echo "Error: src/$FILE not found."
    exit 1
fi

mkdir -p build
cd build || exit

# Clean previous simulation artifacts
rm -rf xsim.dir *.jou *.log *.pb

# Detect top module
TOP=$(grep -m1 '^module' "../src/$FILE" | awk '{print $2}' | sed 's/(.*//;s/;//')

if [ -z "$TOP" ]; then
    echo "Could not determine top module."
    exit 1
fi

clear

echo "=========================================="
echo " SystemVerilog Runner"
echo "=========================================="
echo
echo "File      : $FILE"
echo "Top Module: $TOP"
echo

echo "[1/3] Compiling..."

# Compile every package first, then the requested file
PKGS=$(find ../src -maxdepth 1 -name "*_pkg.sv" | sort)

if [ -n "$PKGS" ]; then
    xvlog -sv $PKGS "../src/$FILE"
else
    xvlog -sv "../src/$FILE"
fi

if [ $? -ne 0 ]; then
    echo
    echo "Compilation failed."
    exit 1
fi

echo
echo "[2/3] Elaborating..."

xelab "$TOP" -s sim

if [ $? -ne 0 ]; then
    echo
    echo "Elaboration failed."
    exit 1
fi

echo
echo "[3/3] Running..."
echo

xsim sim -runall

echo
echo "=========================================="
echo " Finished Successfully"
echo "=========================================="

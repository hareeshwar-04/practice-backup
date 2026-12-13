#!/bin/bash

mkdir -p build
cd build || exit 1

rm -rf xsim.dir *.jou *.log *.pb

clear

LOGFILE="simulation_output.txt"

echo "====================================" | tee "$LOGFILE"
echo "       Verification Project" | tee -a "$LOGFILE"
echo "====================================" | tee -a "$LOGFILE"
echo | tee -a "$LOGFILE"

echo "[1/3] Compiling..." | tee -a "$LOGFILE"
echo | tee -a "$LOGFILE"

xvlog -sv ../rtl/*.sv ../tb/top_tb.sv 2>&1 | tee -a "$LOGFILE"

if [ ${PIPESTATUS[0]} -ne 0 ]; then
    echo | tee -a "$LOGFILE"
    echo "Compilation Failed!" | tee -a "$LOGFILE"
    exit 1
fi

echo | tee -a "$LOGFILE"
echo "[2/3] Elaborating..." | tee -a "$LOGFILE"
echo | tee -a "$LOGFILE"

xelab top_tb -s sim 2>&1 | tee -a "$LOGFILE"

if [ ${PIPESTATUS[0]} -ne 0 ]; then
    echo | tee -a "$LOGFILE"
    echo "Elaboration Failed!" | tee -a "$LOGFILE"
    exit 1
fi

echo | tee -a "$LOGFILE"
echo "[3/3] Running Simulation..." | tee -a "$LOGFILE"
echo | tee -a "$LOGFILE"

xsim sim -runall 2>&1 | tee -a "$LOGFILE"

if [ ${PIPESTATUS[0]} -ne 0 ]; then
    echo | tee -a "$LOGFILE"
    echo "Simulation Failed!" | tee -a "$LOGFILE"
    exit 1
fi

echo | tee -a "$LOGFILE"
echo "====================================" | tee -a "$LOGFILE"
echo " Simulation Finished Successfully" | tee -a "$LOGFILE"
echo "====================================" | tee -a "$LOGFILE"

echo
echo "Log saved to: build/$LOGFILE"
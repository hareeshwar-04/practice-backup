#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VIEWER_DIR="/home/hareeshwar/.gemini/antigravity/scratch/basys3_vga_env/viewer"
BUILD_DIR="$ROOT/build/verilator"
mkdir -p "$BUILD_DIR"

# Copy ROM init files so Verilator $readmemh finds them from cwd
cp -f "$ROOT/rtl/firmware.mem" "$ROOT/rtl/inv_d2_lut.mem" "$ROOT/rtl/font8x8.mem" "$BUILD_DIR/"

if [ ! -x "$BUILD_DIR/obj_dir/Vluxcore_top" ] || [ "${1:-}" = "--rebuild" ]; then
  [ "${1:-}" = "--rebuild" ] && shift || true
  echo "[BUILD] Compiling LuxCore-RV32 with Verilator + SDL2..."
  verilator --cc --exe --build -j "$(nproc)" \
    --top-module luxcore_top \
    --prefix Vluxcore_top \
    -Mdir "$BUILD_DIR/obj_dir" \
    -DSIM_BYPASS_MMCM \
    -Wno-WIDTH -Wno-UNOPTFLAT -Wno-BLKSEQ -Wno-INITIALDLY -Wno-LATCH -Wno-CASEINCOMPLETE -Wno-UNSIGNED \
    -O3 --x-assign fast --x-initial fast --noassert \
    -CFLAGS "-O3 -std=c++17 -I$VIEWER_DIR $(pkg-config --cflags sdl2)" \
    -LDFLAGS "$(pkg-config --libs sdl2)" \
    "$ROOT/rtl/luxcore_pkg.sv" \
    "$ROOT/rtl/ray_engine.sv" \
    "$ROOT/rtl/rv32i_core.sv" \
    "$ROOT/rtl/vga_subsystem.sv" \
    "$ROOT/rtl/basys3_io.sv" \
    "$ROOT/rtl/luxcore_top.sv" \
    "$VIEWER_DIR/vga_monitor.cpp" \
    "$ROOT/tb/verilator_main.cpp"
fi

cd "$BUILD_DIR"
exec "$BUILD_DIR/obj_dir/Vluxcore_top" "$@"

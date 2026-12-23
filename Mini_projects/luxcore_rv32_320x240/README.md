# LuxCore-RV32

32-bit RV32I Application-Specific Instruction-Set Processor (ASIP) for the **Digilent Basys 3 FPGA (`xc7a35tcpg236-1`)** with dedicated `custom-0` hardware instructions for real-time 2D supercover ray-traversal, multi-material attenuation, first-hit ranging, and saturating RGB332 color blending — driving a live **640×480 @ 60 Hz VGA** display strictly from on-chip BRAM.

## Quick Start (Watch All 5 Modes Live on Your Laptop!)
```bash
cd /home/hareeshwar/practice/Mini_projects/luxcore_rv32_antigravity
make sim_live
```
**Virtual Basys 3 Controls:**
- **`0`**: Toggle `SW0` (Hardware `custom-0` ray engine ON/OFF vs bit-exact SW fallback!)
- **`1`, `2`, `3`**: Toggle `SW[3:1]` application mode (`000`–`100`):
  - `000` (all off): **Dynamic 2D RGB Lighting** (`RAY.ATTEN` + `RGB.ADD`)
  - `001` (`1`): **Indoor Wi-Fi / 5G RF Heatmap** (`WALL_PENALTY=40`)
  - `010` (`2`): **CCTV Blind-Spot Viewshed** (`WALL_PENALTY=255`)
  - `011` (`1`+`2`): **Robotics 2D LiDAR & AMCL Particle Filter** (`RAY.DIST`)
  - `100` (`3`): **First-Person 3D Walkthrough — Wolfenstein Style** (`RAY.DIST`)
- **Arrow keys / `W` `A` `D`**: Move active light/router/camera/robot, or walk & turn in 3D mode
- **`Space` / `Enter` (`BTNC`)**: Cycle active emitter/router/camera, or trigger AMCL "Kidnap Robot" scatter
- **`S`**: Save VGA snapshot (`vga_frame_XXXX.ppm`) | **`P`**: Pause | **`Esc`**: Quit

## Directory Layout
- `rtl/` — `luxcore_pkg.sv`, `ray_engine.sv`, `rv32i_core.sv`, `vga_subsystem.sv`, `basys3_io.sv`, `luxcore_top.sv` + generated ROMs (`firmware.mem`, `inv_d2_lut.mem`, `font8x8.mem`)
- `fw/` — `linker.ld`, `crt0.S`, `luxcore.h`, `main.c`, `gen_tables.py`
- `tb/` — `tb_ray_engine_uvm.sv` (IEEE 1800.2 UVM 1.2), `tb_rv32i_isa.sv` (RV32I + custom-0 + UART loopback), `verilator_main.cpp` (live SDL2 viewer + 5-mode batch capture)
- `syn/` — `build_basys3.tcl` (Vivado 2025.2 synth → opt → place → phys_opt → route → DRC → bitstream)
- `constraints/` — `basys3.xdc` (100 MHz `W5`, VGA, 16 SW, 16 LED, 7-seg, 5 BTN, UART)
- `scripts/` — `bin2mem.py`, `run_live_vga.sh`, `check_metrics.py`

## Build & Verify Targets
```bash
make fw           # Compile unified 5-mode RV32I C firmware -> rtl/firmware.mem
make lint         # Strict slang SystemVerilog lint (0 errors, 0 warnings)
make sim_uvm      # Vivado xsim UVM 1.2 testbench (314 txns, scoreboard + FuncCov)
make sim_isa      # RV32I ISA + custom-0 + BRAM stall + UART 115200 loopback TB
make sim_capture  # Verilator 5-mode VGA capture -> build/captures/mode*.png
make sim_live     # Live interactive SDL2 Virtual Basys 3 VGA window
make vivado       # Full Vivado synth/impl/timing/DRC/bitstream -> build/vivado/luxcore_top.bit
```

## Custom-0 ISA (`opcode = 7'b0001011`, `funct7 = 7'b0000000`)
| Mnemonic | `funct3` | `rs1` | `rs2` | `rd` |
|---|---|---|---|---|
| `RAY.ATTEN` | `000` | `{16'b0, y1, x1}` | `{16'b0, y2, x2}` | `{24'b0, intensity[7:0]}` |
| `RAY.DIST` | `001` | `{16'b0, y1, x1}` | `{16'b0, dy_s, dx_s}` | `{16'b0, hit_type[1:0], steps[13:0]}` |
| `RGB.ADD` | `010` | `{24'b0, pix_a}` | `{24'b0, pix_b}` | `{24'b0, blended}` |

## Flashing the Real Basys 3 Later
Open Vivado Hardware Manager and program `build/vivado/luxcore_top.bit` over USB-JTAG, then connect any 640×480 VGA monitor to the onboard VGA port.

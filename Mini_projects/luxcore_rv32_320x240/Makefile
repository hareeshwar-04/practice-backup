ROOT   := $(CURDIR)
RVGCC  := /home/hareeshwar/AMDDesignTools/2025.2/gnu/riscv/lin/bin/riscv64-unknown-elf-gcc
VIEWER := /home/hareeshwar/.gemini/antigravity/scratch/basys3_vga_env/scripts/ppm_to_media.py

# Single ordered RTL file lists (package first, leaves before wrappers)
RTL_PKG  := rtl/pkg/luxcore_pkg.sv
RTL_RAY  := rtl/ray/ray_grid_mem.sv rtl/ray/dda_stepper.sv rtl/ray/atten_calc.sv rtl/ray/ray_engine.sv
RTL_CORE := rtl/core/rv32i_imm_gen.sv rtl/core/rv32i_regfile.sv rtl/core/rv32i_alu.sv rtl/core/rv32i_lsu_align.sv rtl/core/rv32i_core.sv
RTL_VGA  := rtl/vga/vga_timing.sv rtl/vga/vga_fb_mem.sv rtl/vga/vga_hud_overlay.sv rtl/vga/vga_subsystem.sv
RTL_IO   := rtl/io/btn_debounce.sv rtl/io/seg7_driver.sv rtl/io/uart_tx.sv rtl/io/uart_rx.sv rtl/io/basys3_io.sv
RTL_TOP  := rtl/top/clk_rst_gen.sv rtl/top/luxcore_mem_bus.sv rtl/top/luxcore_top.sv
RTL_ALL  := $(RTL_PKG) $(RTL_RAY) $(RTL_CORE) $(RTL_VGA) $(RTL_IO) $(RTL_TOP)

.PHONY: all gen fw lint sim_uvm sim_isa sim_capture sim_live vivado clean

all: gen fw lint sim_uvm sim_isa sim_capture vivado

gen:
	python3 fw/gen_tables.py

fw: gen
	mkdir -p build/fw
	$(RVGCC) -march=rv32i -mabi=ilp32 -Os -Wall -Wextra \
	  -ffreestanding -nostdlib -nostartfiles \
	  -T fw/linker.ld fw/crt0.S fw/main.c -lgcc -o build/fw/firmware.elf
	llvm-objcopy -O binary build/fw/firmware.elf build/fw/firmware.bin
	python3 scripts/bin2mem.py build/fw/firmware.bin rtl/firmware.mem 8192
	llvm-size build/fw/firmware.elf

lint:
	slang -DSIM_BYPASS_MMCM $(RTL_ALL) --top luxcore_top

sim_uvm: gen
	mkdir -p build/uvm
	cp -f rtl/inv_d2_lut.mem build/uvm/
	cd build/uvm && xvlog --sv -L uvm $(addprefix ../../,$(RTL_PKG) $(RTL_RAY)) ../../tb/tb_ray_engine_uvm.sv
	cd build/uvm && xelab tb_ray_engine_uvm -L uvm -s uvm_sim -timescale 1ns/1ps
	cd build/uvm && xsim uvm_sim -R

sim_isa: gen
	mkdir -p build/isa
	cp -f rtl/inv_d2_lut.mem build/isa/
	cd build/isa && xvlog --sv $(addprefix ../../,$(RTL_PKG) $(RTL_RAY) $(RTL_CORE) $(RTL_IO)) ../../tb/tb_rv32i_isa.sv
	cd build/isa && xelab tb_rv32i_isa -s isa_sim -timescale 1ns/1ps
	cd build/isa && xsim isa_sim -R

sim_capture: fw
	chmod +x scripts/run_live_vga.sh
	mkdir -p build/captures
	./scripts/run_live_vga.sh --rebuild --capture-modes "$(ROOT)/build/captures"
	python3 $(VIEWER) "$(ROOT)/build/captures/mode*.ppm" -o "$(ROOT)/build/captures"

sim_live: fw
	chmod +x scripts/run_live_vga.sh
	./scripts/run_live_vga.sh

vivado: fw
	vivado -mode batch -source syn/build_basys3.tcl -log build/vivado/vivado.log -journal build/vivado/vivado.jou

clean:
	rm -rf build

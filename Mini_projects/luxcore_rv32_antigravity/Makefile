ROOT   := $(CURDIR)
RVGCC  := /home/hareeshwar/AMDDesignTools/2025.2/gnu/riscv/lin/bin/riscv64-unknown-elf-gcc
VIEWER := /home/hareeshwar/.gemini/antigravity/scratch/basys3_vga_env/scripts/ppm_to_media.py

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
	slang -DSIM_BYPASS_MMCM rtl/luxcore_pkg.sv rtl/ray_engine.sv rtl/rv32i_core.sv \
	  rtl/vga_subsystem.sv rtl/basys3_io.sv rtl/luxcore_top.sv --top luxcore_top

sim_uvm: gen
	mkdir -p build/uvm
	cp -f rtl/inv_d2_lut.mem build/uvm/
	cd build/uvm && xvlog --sv -L uvm ../../rtl/luxcore_pkg.sv ../../rtl/ray_engine.sv ../../tb/tb_ray_engine_uvm.sv
	cd build/uvm && xelab tb_ray_engine_uvm -L uvm -s uvm_sim -timescale 1ns/1ps
	cd build/uvm && xsim uvm_sim -R

sim_isa: gen
	mkdir -p build/isa
	cp -f rtl/inv_d2_lut.mem build/isa/
	cd build/isa && xvlog --sv ../../rtl/luxcore_pkg.sv ../../rtl/ray_engine.sv ../../rtl/rv32i_core.sv ../../rtl/basys3_io.sv ../../tb/tb_rv32i_isa.sv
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

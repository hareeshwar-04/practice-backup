# Vivado 2025.2 Batch Flow for LuxCore-RV32 on Digilent Basys 3 (xc7a35tcpg236-1)
set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize "$script_dir/.."]
set out_dir    "$root_dir/build/vivado"
file mkdir $out_dir

set part xc7a35tcpg236-1

# Copy ROM/BRAM init files into out_dir so $readmemh resolves cleanly during synth
file copy -force "$root_dir/rtl/firmware.mem"   "$out_dir/firmware.mem"
file copy -force "$root_dir/rtl/inv_d2_lut.mem" "$out_dir/inv_d2_lut.mem"
file copy -force "$root_dir/rtl/font8x8.mem"    "$out_dir/font8x8.mem"
cd $out_dir

# Ordered RTL list: package first, leaf modules before hierarchical wrappers
read_verilog -sv [list \
    "$root_dir/rtl/pkg/luxcore_pkg.sv" \
    "$root_dir/rtl/ray/ray_grid_mem.sv" \
    "$root_dir/rtl/ray/dda_stepper.sv" \
    "$root_dir/rtl/ray/atten_calc.sv" \
    "$root_dir/rtl/ray/ray_engine.sv" \
    "$root_dir/rtl/core/rv32i_imm_gen.sv" \
    "$root_dir/rtl/core/rv32i_regfile.sv" \
    "$root_dir/rtl/core/rv32i_alu.sv" \
    "$root_dir/rtl/core/rv32i_lsu_align.sv" \
    "$root_dir/rtl/core/rv32i_core.sv" \
    "$root_dir/rtl/vga/vga_timing.sv" \
    "$root_dir/rtl/vga/vga_fb_mem.sv" \
    "$root_dir/rtl/vga/vga_hud_overlay.sv" \
    "$root_dir/rtl/vga/vga_subsystem.sv" \
    "$root_dir/rtl/io/btn_debounce.sv" \
    "$root_dir/rtl/io/seg7_driver.sv" \
    "$root_dir/rtl/io/uart_tx.sv" \
    "$root_dir/rtl/io/uart_rx.sv" \
    "$root_dir/rtl/io/basys3_io.sv" \
    "$root_dir/rtl/top/clk_rst_gen.sv" \
    "$root_dir/rtl/top/luxcore_mem_bus.sv" \
    "$root_dir/rtl/top/luxcore_top.sv" \
]

read_xdc "$root_dir/constraints/basys3.xdc"

synth_design -top luxcore_top -part $part
report_utilization -file "$out_dir/post_synth_util.rpt"
report_timing_summary -file "$out_dir/post_synth_timing.rpt"

opt_design
place_design
phys_opt_design
route_design

report_utilization -file "$out_dir/post_route_util.rpt"
report_timing_summary -file "$out_dir/post_route_timing.rpt"
report_drc -file "$out_dir/post_route_drc.rpt"
report_power -file "$out_dir/post_route_power.rpt"

write_bitstream -force "$out_dir/luxcore_top.bit"
write_checkpoint -force "$out_dir/luxcore_top_routed.dcp"

puts "=== VIVADO BUILD COMPLETE: $out_dir/luxcore_top.bit ==="
exit

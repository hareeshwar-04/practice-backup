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

read_verilog -sv [list \
    "$root_dir/rtl/luxcore_pkg.sv" \
    "$root_dir/rtl/ray_engine.sv" \
    "$root_dir/rtl/rv32i_core.sv" \
    "$root_dir/rtl/vga_subsystem.sv" \
    "$root_dir/rtl/basys3_io.sv" \
    "$root_dir/rtl/luxcore_top.sv" \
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

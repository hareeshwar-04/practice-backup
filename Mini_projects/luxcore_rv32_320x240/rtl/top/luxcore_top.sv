`timescale 1ns / 1ps

// LuxCore-RV32 Top-Level SoC for Digilent Basys 3 (xc7a35tcpg236-1)
// Pure structural wrapper connecting clk_rst_gen, rv32i_core, luxcore_mem_bus,
// ray_engine, vga_subsystem, and basys3_io on a single 25.0 MHz clock domain.
module luxcore_top #(
    parameter string IMEM_FILE       = "firmware.mem",
    parameter string LUT_FILE        = "inv_d2_lut.mem",
    parameter string FONT_FILE       = "font8x8.mem",
    parameter int    DEBOUNCE_CYCLES = 250_000,
    parameter int    SEG_MUX_BIT     = 14,
    parameter bit    SIM_BYPASS_MMCM = 1'b0
) (
    input  logic        clk,      // 100 MHz Basys 3 oscillator (W5)
    input  logic [15:0] sw,
    input  logic        btnU,
    input  logic        btnD,
    input  logic        btnL,
    input  logic        btnR,
    input  logic        btnC,
    output logic [15:0] led,
    output logic [6:0]  seg,
    output logic        dp,
    output logic [3:0]  an,
    output logic [3:0]  vgaRed,
    output logic [3:0]  vgaGreen,
    output logic [3:0]  vgaBlue,
    output logic        Hsync,
    output logic        Vsync,
    input  logic        RsRx,
    output logic        RsTx
);
    // Clock & reset
    logic clk_sys, rst;

    clk_rst_gen #(.SIM_BYPASS_MMCM(SIM_BYPASS_MMCM)) u_clk_rst (
        .clk_in_100m (clk),
        .clk_sys     (clk_sys),
        .rst         (rst)
    );

    // Interconnect wires
    logic [31:0] imem_addr, imem_rdata;
    logic        dmem_re, dmem_we;
    logic [3:0]  dmem_wstrb;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic        dmem_is_sync_rd;
    logic [7:0]  wr_byte_lane;

    logic        sel_fb, sel_clut, sel_hud, sel_ray, sel_io;
    logic [7:0]  fb_rdata, hud_rdata;
    logic [31:0] ray_mmio_rdata, ray_mmio_wdata, io_rdata;

    logic        ray_valid, ray_ready;
    logic [2:0]  ray_funct3;
    logic [31:0] ray_rs1, ray_rs2, ray_result;
    logic [31:0] dbg_pc;
    logic        dbg_retire;

    logic        vblank, fb_dbl_en, fb_swap_req, fb_swap_pending;

    // 1. RV32I processor core
    rv32i_core u_cpu (
        .clk             (clk_sys),
        .rst             (rst),
        .imem_addr       (imem_addr),
        .imem_rdata      (imem_rdata),
        .dmem_re         (dmem_re),
        .dmem_we         (dmem_we),
        .dmem_wstrb      (dmem_wstrb),
        .dmem_addr       (dmem_addr),
        .dmem_wdata      (dmem_wdata),
        .dmem_rdata      (dmem_rdata),
        .dmem_is_sync_rd (dmem_is_sync_rd),
        .ray_valid       (ray_valid),
        .ray_funct3      (ray_funct3),
        .ray_rs1         (ray_rs1),
        .ray_rs2         (ray_rs2),
        .ray_ready       (ray_ready),
        .ray_result      (ray_result),
        .dbg_pc          (dbg_pc),
        .dbg_retire      (dbg_retire)
    );

    // 2. On-chip memories & MMIO bus fabric
    luxcore_mem_bus #(.IMEM_FILE(IMEM_FILE)) u_bus (
        .clk             (clk_sys),
        .imem_addr       (imem_addr),
        .imem_rdata      (imem_rdata),
        .dmem_re         (dmem_re),
        .dmem_we         (dmem_we),
        .dmem_wstrb      (dmem_wstrb),
        .dmem_addr       (dmem_addr),
        .dmem_wdata      (dmem_wdata),
        .dmem_rdata      (dmem_rdata),
        .dmem_is_sync_rd (dmem_is_sync_rd),
        .wr_byte_lane    (wr_byte_lane),
        .sel_fb          (sel_fb),
        .sel_clut        (sel_clut),
        .sel_hud         (sel_hud),
        .sel_ray         (sel_ray),
        .sel_io          (sel_io),
        .fb_rdata        (fb_rdata),
        .hud_rdata       (hud_rdata),
        .ray_mmio_rdata  (ray_mmio_rdata),
        .io_rdata        (io_rdata)
    );

    // 3. Ray traversal & color blending coprocessor
    assign ray_mmio_wdata = (dmem_addr[11:0] == 12'h800) ? dmem_wdata : {24'b0, wr_byte_lane};

    ray_engine #(.LUT_FILE(LUT_FILE)) u_ray (
        .clk        (clk_sys),
        .rst        (rst),
        .mmio_we    (dmem_we && sel_ray),
        .mmio_addr  (dmem_addr[11:0]),
        .mmio_wdata (ray_mmio_wdata),
        .mmio_rdata (ray_mmio_rdata),
        .ray_valid  (ray_valid),
        .ray_funct3 (ray_funct3),
        .ray_rs1    (ray_rs1),
        .ray_rs2    (ray_rs2),
        .ray_ready  (ray_ready),
        .ray_result (ray_result)
    );

    // 4. 640x480 @ 60 Hz VGA subsystem (dual-bank FB, CLUT, 80x4 HUD)
    vga_subsystem #(.FONT_FILE(FONT_FILE)) u_vga (
        .clk             (clk_sys),
        .rst             (rst),
        .fb_we           (dmem_we && sel_fb),
        .fb_addr         (dmem_addr[16:0]),
        .fb_wdata        (wr_byte_lane),
        .fb_rdata        (fb_rdata),
        .clut_we         (dmem_we && sel_clut),
        .clut_addr       (dmem_addr[9:2]),
        .clut_wdata      (dmem_wdata[11:0]),
        .hud_we          (dmem_we && sel_hud),
        .hud_addr        (dmem_addr[8:0]),
        .hud_wdata       (wr_byte_lane),
        .hud_rdata       (hud_rdata),
        .vblank          (vblank),
        .fb_dbl_en       (fb_dbl_en),
        .fb_swap_req     (fb_swap_req),
        .fb_swap_pending (fb_swap_pending),
        .vgaRed          (vgaRed),
        .vgaGreen        (vgaGreen),
        .vgaBlue         (vgaBlue),
        .Hsync           (Hsync),
        .Vsync           (Vsync)
    );

    // 5. Basys 3 board I/O & UART peripheral block
    basys3_io #(
        .CLK_HZ          (25_000_000),
        .BAUD_RATE       (115_200),
        .DEBOUNCE_CYCLES (DEBOUNCE_CYCLES),
        .SEG_MUX_BIT     (SEG_MUX_BIT)
    ) u_io (
        .clk             (clk_sys),
        .rst             (rst),
        .io_re           (dmem_re && sel_io),
        .io_we           (dmem_we && sel_io),
        .io_addr         (dmem_addr[7:0]),
        .io_wdata        (dmem_wdata),
        .io_rdata        (io_rdata),
        .vblank          (vblank),
        .fb_dbl_en       (fb_dbl_en),
        .fb_swap_req     (fb_swap_req),
        .fb_swap_pending (fb_swap_pending),
        .sw              (sw),
        .btnU            (btnU),
        .btnD            (btnD),
        .btnL            (btnL),
        .btnR            (btnR),
        .btnC            (btnC),
        .led             (led),
        .seg             (seg),
        .dp              (dp),
        .an              (an),
        .RsRx            (RsRx),
        .RsTx            (RsTx)
    );
endmodule

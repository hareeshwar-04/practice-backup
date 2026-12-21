`timescale 1ns / 1ps

// LuxCore-RV32 Top-Level SoC for Digilent Basys 3 (xc7a35tcpg236-1)
// Single 25.0 MHz clock domain across CPU, Ray Engine, BRAMs, and VGA controller.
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
    import luxcore_pkg::*;

    // -------------------------------------------------------------------------
    // Clock Generation: 100 MHz -> 25.0 MHz single system/pixel clock
    // -------------------------------------------------------------------------
    logic clk_sys, mmcm_locked;

`ifdef SIM_BYPASS_MMCM
    logic [1:0] div_q = 2'd0;
    always_ff @(posedge clk) div_q <= div_q + 2'd1;
    assign clk_sys     = div_q[1]; // 100 MHz / 4 = 25 MHz
    assign mmcm_locked = 1'b1;
`else
    generate
        if (SIM_BYPASS_MMCM) begin : g_sim_clk
            logic [1:0] div_q = 2'd0;
            always_ff @(posedge clk) div_q <= div_q + 2'd1;
            assign clk_sys     = div_q[1]; // 100 MHz / 4 = 25 MHz
            assign mmcm_locked = 1'b1;
        end else begin : g_mmcm
            logic clk_fb, clk_25_raw;
            MMCME2_BASE #(
                .CLKIN1_PERIOD  (10.0),    // 100 MHz
                .CLKFBOUT_MULT_F(10.0),    // VCO = 1000 MHz
                .CLKOUT0_DIVIDE_F(40.0),   // 25.0 MHz exact
                .DIVCLK_DIVIDE  (1)
            ) u_mmcm (
                .CLKIN1  (clk),
                .CLKFBIN (clk_fb),
                .CLKFBOUT(clk_fb),
                .CLKOUT0 (clk_25_raw),
                .LOCKED  (mmcm_locked),
                .PWRDWN  (1'b0),
                .RST     (1'b0),
                .CLKFBOUTB(), .CLKOUT0B(), .CLKOUT1(), .CLKOUT1B(),
                .CLKOUT2(), .CLKOUT2B(), .CLKOUT3(), .CLKOUT3B(),
                .CLKOUT4(), .CLKOUT5(), .CLKOUT6()
            );
            BUFG u_bufg (.I(clk_25_raw), .O(clk_sys));
        end
    endgenerate
`endif

    // Reset: hold during MMCM unlock or simultaneous BTNU+BTND?
    // Keep BTNC free for app cycling/scatter! Power-on reset runs automatically for 16 cycles.
    logic [4:0] por_cnt = 5'd0;
    logic       rst;
    always_ff @(posedge clk_sys) begin
        if (!mmcm_locked)       por_cnt <= 5'd0;
        else if (por_cnt < 5'd16) por_cnt <= por_cnt + 5'd1;
    end
    assign rst = !mmcm_locked || (por_cnt < 5'd16);

    // -------------------------------------------------------------------------
    // Internal CPU <-> Bus signals
    // -------------------------------------------------------------------------
    logic [31:0] imem_addr, imem_rdata;
    logic        dmem_re, dmem_we;
    logic [3:0]  dmem_wstrb;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic        dmem_is_sync_rd;

    logic        ray_valid, ray_ready;
    logic [2:0]  ray_funct3;
    logic [31:0] ray_rs1, ray_rs2, ray_result;
    logic [31:0] dbg_pc;
    logic        dbg_retire;

    rv32i_core u_cpu (
        .clk           (clk_sys),
        .rst           (rst),
        .imem_addr     (imem_addr),
        .imem_rdata    (imem_rdata),
        .dmem_re       (dmem_re),
        .dmem_we       (dmem_we),
        .dmem_wstrb    (dmem_wstrb),
        .dmem_addr     (dmem_addr),
        .dmem_wdata    (dmem_wdata),
        .dmem_rdata    (dmem_rdata),
        .dmem_is_sync_rd(dmem_is_sync_rd),
        .ray_valid     (ray_valid),
        .ray_funct3    (ray_funct3),
        .ray_rs1       (ray_rs1),
        .ray_rs2       (ray_rs2),
        .ray_ready     (ray_ready),
        .ray_result    (ray_result),
        .dbg_pc        (dbg_pc),
        .dbg_retire    (dbg_retire)
    );

    // -------------------------------------------------------------------------
    // Instruction BRAM (32 KB = 8192 x 32-bit @ 0x0000_0000)
    // -------------------------------------------------------------------------
    (* rom_style = "block" *) logic [31:0] imem [0:8191];
    initial begin
        $readmemh(IMEM_FILE, imem);
    end

    always_ff @(posedge clk_sys) begin
        imem_rdata <= imem[imem_addr[14:2]];
    end

    // Also allow read-only data access to IMEM (for .rodata strings/constants in 0x0000_xxxx!)
    logic [31:0] imem_d_rdata;
    always_ff @(posedge clk_sys) begin
        imem_d_rdata <= imem[dmem_addr[14:2]];
    end

    // -------------------------------------------------------------------------
    // Data BRAM (16 KB = 4096 x 32-bit @ 0x0001_0000) with byte enables
    // -------------------------------------------------------------------------
    (* ram_style = "block" *) logic [31:0] dmem [0:4095];

    logic sel_imem_d, sel_dmem, sel_fb, sel_clut, sel_hud, sel_ray, sel_io;
    assign sel_imem_d = (dmem_addr[31:28] == REG_MEM) && (dmem_addr[16] == 1'b0);
    assign sel_dmem   = (dmem_addr[31:28] == REG_MEM) && (dmem_addr[16] == 1'b1);
    assign sel_fb     = (dmem_addr[31:28] == REG_VGA) && (dmem_addr[19:16] == 4'h0);
    assign sel_clut   = (dmem_addr[31:28] == REG_VGA) && (dmem_addr[19:16] == 4'h1);
    assign sel_hud    = (dmem_addr[31:28] == REG_VGA) && (dmem_addr[19:16] == 4'h2);
    assign sel_ray    = (dmem_addr[31:28] == REG_RAY);
    assign sel_io     = (dmem_addr[31:28] == REG_IO);

    logic [31:0] dmem_q;
    always_ff @(posedge clk_sys) begin
        if (dmem_we && sel_dmem) begin
            if (dmem_wstrb[0]) dmem[dmem_addr[13:2]][7:0]   <= dmem_wdata[7:0];
            if (dmem_wstrb[1]) dmem[dmem_addr[13:2]][15:8]  <= dmem_wdata[15:8];
            if (dmem_wstrb[2]) dmem[dmem_addr[13:2]][23:16] <= dmem_wdata[23:16];
            if (dmem_wstrb[3]) dmem[dmem_addr[13:2]][31:24] <= dmem_wdata[31:24];
        end
        dmem_q <= dmem[dmem_addr[13:2]];
    end

    // Byte extraction for SB writes into byte-addressed FB / HUD / Material Grid
    logic [7:0] wr_byte_lane;
    always_comb begin
        case (dmem_addr[1:0])
            2'b00: wr_byte_lane = dmem_wdata[7:0];
            2'b01: wr_byte_lane = dmem_wdata[15:8];
            2'b10: wr_byte_lane = dmem_wdata[23:16];
            2'b11: wr_byte_lane = dmem_wdata[31:24];
            default: wr_byte_lane = dmem_wdata[7:0];
        endcase
    end

    // -------------------------------------------------------------------------
    // Ray Engine Coprocessor (0x2000_xxxx)
    // -------------------------------------------------------------------------
    logic [31:0] ray_mmio_rdata;
    logic [31:0] ray_mmio_wdata;
    assign ray_mmio_wdata = (dmem_addr[11:0] == 12'h800) ? dmem_wdata : {24'b0, wr_byte_lane};

    ray_engine #(
        .LUT_FILE(LUT_FILE)
    ) u_ray (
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

    // -------------------------------------------------------------------------
    // VGA Subsystem (0x1000_xxxx FB, 0x1001_xxxx CLUT, 0x1002_xxxx HUD)
    // -------------------------------------------------------------------------
    logic [7:0] fb_rdata_b, hud_rdata_b;
    logic       vblank, fb_dbl_en, fb_swap_req, fb_swap_pending;

    vga_subsystem #(
        .FONT_FILE(FONT_FILE)
    ) u_vga (
        .clk        (clk_sys),
        .rst        (rst),
        .fb_we      (dmem_we && sel_fb),
        .fb_addr    (dmem_addr[14:0]),
        .fb_wdata   (wr_byte_lane),
        .fb_rdata   (fb_rdata_b),
        .clut_we    (dmem_we && sel_clut),
        .clut_addr  (dmem_addr[9:2]),
        .clut_wdata (dmem_wdata[11:0]),
        .hud_we     (dmem_we && sel_hud),
        .hud_addr   (dmem_addr[8:0]),
        .hud_wdata  (wr_byte_lane),
        .hud_rdata  (hud_rdata_b),
        .vblank          (vblank),
        .fb_dbl_en       (fb_dbl_en),
        .fb_swap_req     (fb_swap_req),
        .fb_swap_pending (fb_swap_pending),
        .vgaRed          (vgaRed),
        .vgaGreen   (vgaGreen),
        .vgaBlue    (vgaBlue),
        .Hsync      (Hsync),
        .Vsync      (Vsync)
    );

    // -------------------------------------------------------------------------
    // Basys 3 I/O Block (0x3000_xxxx)
    // -------------------------------------------------------------------------
    logic [31:0] io_rdata;

    basys3_io #(
        .CLK_HZ         (25_000_000),
        .BAUD_RATE      (115_200),
        .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES),
        .SEG_MUX_BIT    (SEG_MUX_BIT)
    ) u_io (
        .clk     (clk_sys),
        .rst     (rst),
        .io_re   (dmem_re && sel_io),
        .io_we   (dmem_we && sel_io),
        .io_addr (dmem_addr[7:0]),
        .io_wdata(dmem_wdata),
        .io_rdata(io_rdata),
        .vblank          (vblank),
        .fb_dbl_en       (fb_dbl_en),
        .fb_swap_req     (fb_swap_req),
        .fb_swap_pending (fb_swap_pending),
        .sw              (sw),
        .btnU    (btnU),
        .btnD    (btnD),
        .btnL    (btnL),
        .btnR    (btnR),
        .btnC    (btnC),
        .led     (led),
        .seg     (seg),
        .dp      (dp),
        .an      (an),
        .RsRx    (RsRx),
        .RsTx    (RsTx)
    );

    // -------------------------------------------------------------------------
    // Read Data Mux & Synchronous Read Indicator
    // -------------------------------------------------------------------------
    assign dmem_is_sync_rd = sel_imem_d || sel_dmem || sel_fb || sel_hud;

    always_comb begin
        if (sel_imem_d)     dmem_rdata = imem_d_rdata;
        else if (sel_dmem)  dmem_rdata = dmem_q;
        else if (sel_fb)    dmem_rdata = {4{fb_rdata_b}};
        else if (sel_hud)   dmem_rdata = {4{hud_rdata_b}};
        else if (sel_ray)   dmem_rdata = ray_mmio_rdata;
        else if (sel_io)    dmem_rdata = io_rdata;
        else                dmem_rdata = 32'd0;
    end
endmodule

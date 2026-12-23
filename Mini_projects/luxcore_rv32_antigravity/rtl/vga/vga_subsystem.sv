`timescale 1ns / 1ps

// LuxCore-RV32 VGA Display Subsystem (top wrapper)
// - Instantiates vga_timing, vga_fb_mem, and vga_hud_overlay
// - Holds 256 x 12-bit Palette CLUT (default RGB332 -> RGB444)
// - Maintains exact 2-stage pipeline aligning sync, framebuffer, CLUT, and HUD.
module vga_subsystem #(
    parameter string FONT_FILE = "font8x8.mem"
) (
    input  logic        clk,
    input  logic        rst,

    // CPU MMIO interface (0x1xxx_xxxx)
    input  logic        fb_we,
    input  logic [14:0] fb_addr,
    input  logic [7:0]  fb_wdata,
    output logic [7:0]  fb_rdata,

    input  logic        clut_we,
    input  logic [7:0]  clut_addr,
    input  logic [11:0] clut_wdata,

    input  logic        hud_we,
    input  logic [8:0]  hud_addr,
    input  logic [7:0]  hud_wdata,
    output logic [7:0]  hud_rdata,

    // Status & double-buffer handshake (explicit ports, no defaults)
    output logic        vblank,
    input  logic        fb_dbl_en,
    input  logic        fb_swap_req,
    output logic        fb_swap_pending,

    // Physical VGA pins
    output logic [3:0]  vgaRed,
    output logic [3:0]  vgaGreen,
    output logic [3:0]  vgaBlue,
    output logic        Hsync,
    output logic        Vsync
);
    // Stage 0 timing signals
    logic [9:0] h_cnt, v_cnt;
    logic       hs_s0, vs_s0, vo_s0;

    vga_timing u_timing (
        .clk    (clk),
        .rst    (rst),
        .h_cnt  (h_cnt),
        .v_cnt  (v_cnt),
        .hs_s0  (hs_s0),
        .vs_s0  (vs_s0),
        .vo_s0  (vo_s0),
        .vblank (vblank)
    );

    // Dual-bank framebuffer
    logic [7:0] vga_fb_byte;

    vga_fb_mem u_fb (
        .clk             (clk),
        .rst             (rst),
        .fb_we           (fb_we),
        .fb_addr         (fb_addr),
        .fb_wdata        (fb_wdata),
        .fb_rdata        (fb_rdata),
        .vblank          (vblank),
        .fb_dbl_en       (fb_dbl_en),
        .fb_swap_req     (fb_swap_req),
        .fb_swap_pending (fb_swap_pending),
        .vo_s0           (vo_s0),
        .h_cnt           (h_cnt),
        .v_cnt           (v_cnt),
        .vga_fb_byte     (vga_fb_byte)
    );

    // 256 x 12-bit Palette CLUT (distributed RAM, default RGB332 -> RGB444)
    (* ram_style = "distributed" *) logic [11:0] clut_mem [0:255];
    integer ci;
    initial begin
        for (ci = 0; ci < 256; ci = ci + 1) begin
            clut_mem[ci] = {{ci[7:5], ci[7]}, {ci[4:2], ci[4]}, {ci[1:0], ci[1:0]}};
        end
    end

    always @(posedge clk) begin
        if (clut_we) clut_mem[clut_addr] <= clut_wdata;
    end

    // HUD text overlay & font lookup
    logic       in_hud_s1, font_px_s1;
    logic [7:0] hud_char_s1;

    vga_hud_overlay #(.FONT_FILE(FONT_FILE)) u_hud (
        .clk         (clk),
        .rst         (rst),
        .hud_we      (hud_we),
        .hud_addr    (hud_addr),
        .hud_wdata   (hud_wdata),
        .hud_rdata   (hud_rdata),
        .vo_s0       (vo_s0),
        .h_cnt       (h_cnt),
        .v_cnt       (v_cnt),
        .in_hud_s1   (in_hud_s1),
        .hud_char_s1 (hud_char_s1),
        .font_px_s1  (font_px_s1)
    );

    // Stage 1: align sync signals with synchronous BRAM/HUD reads
    logic hs_s1, vs_s1, vo_s1;
    always_ff @(posedge clk) begin
        if (rst) begin
            hs_s1 <= 1'b1;
            vs_s1 <= 1'b1;
            vo_s1 <= 1'b0;
        end else begin
            hs_s1 <= hs_s0;
            vs_s1 <= vs_s0;
            vo_s1 <= vo_s0;
        end
    end

    // Stage 2: CLUT color lookup + HUD blend -> final registered VGA pins
    logic [11:0] rgb_fb_s1;
    logic        hud_active_s1;

    assign rgb_fb_s1     = clut_mem[vga_fb_byte];
    assign hud_active_s1 = in_hud_s1 && (hud_char_s1 != 8'h00);

    always_ff @(posedge clk) begin
        if (rst) begin
            Hsync    <= 1'b1;
            Vsync    <= 1'b1;
            vgaRed   <= 4'h0;
            vgaGreen <= 4'h0;
            vgaBlue  <= 4'h0;
        end else begin
            Hsync <= hs_s1;
            Vsync <= vs_s1;
            if (!vo_s1) begin
                vgaRed   <= 4'h0;
                vgaGreen <= 4'h0;
                vgaBlue  <= 4'h0;
            end else if (hud_active_s1 && font_px_s1) begin
                vgaRed   <= 4'hF;
                vgaGreen <= 4'hF;
                vgaBlue  <= 4'hF;
            end else if (in_hud_s1 && (hud_char_s1 != 8'h20 && hud_char_s1 != 8'h00)) begin
                vgaRed   <= rgb_fb_s1[11:8] >> 2;
                vgaGreen <= rgb_fb_s1[7:4]  >> 2;
                vgaBlue  <= (rgb_fb_s1[3:0] >> 2) + 4'h1;
            end else if (in_hud_s1) begin
                vgaRed   <= rgb_fb_s1[11:8] >> 1;
                vgaGreen <= rgb_fb_s1[7:4]  >> 1;
                vgaBlue  <= rgb_fb_s1[3:0]  >> 1;
            end else begin
                vgaRed   <= rgb_fb_s1[11:8];
                vgaGreen <= rgb_fb_s1[7:4];
                vgaBlue  <= rgb_fb_s1[3:0];
            end
        end
    end
endmodule

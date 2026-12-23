`timescale 1ns / 1ps

// 80x4 ASCII HUD Text Overlay & 8x8 Bitmap Font Lookup
// Top 16 scanlines = HUD rows 0,1; Bottom 16 scanlines = HUD rows 2,3.
module vga_hud_overlay #(
    parameter string FONT_FILE = "font8x8.mem"
) (
    input  logic       clk,
    input  logic       rst,

    // CPU MMIO interface (0x1002_xxxx, 320 bytes)
    input  logic       hud_we,
    input  logic [8:0] hud_addr,
    input  logic [7:0] hud_wdata,
    output logic [7:0] hud_rdata,

    // Stage 0 VGA coordinates -> Stage 1 aligned HUD signals
    input  logic       vo_s0,
    input  logic [9:0] h_cnt,
    input  logic [9:0] v_cnt,
    output logic       in_hud_s1,
    output logic [7:0] hud_char_s1,
    output logic       font_px_s1
);
    localparam int HUD_SZ = 320; // 80 x 4 characters

    (* ram_style = "distributed" *) logic [7:0] hud_mem [0:HUD_SZ-1];
    integer hi;
    initial begin
        for (hi = 0; hi < HUD_SZ; hi = hi + 1) hud_mem[hi] = 8'h20;
    end

    always @(posedge clk) begin
        if (hud_we && hud_addr < 9'(HUD_SZ)) begin
            hud_mem[hud_addr] <= hud_wdata;
        end
        hud_rdata <= (hud_addr < 9'(HUD_SZ)) ? hud_mem[hud_addr] : 8'h20;
    end

    (* rom_style = "distributed" *) logic [7:0] font_rom [0:1023];
    initial begin
        $readmemh(FONT_FILE, font_rom);
    end

    // Stage 0 HUD cell address decode: row * 80 + col = (row << 6) + (row << 4) + col
    logic       in_hud_s0;
    logic [1:0] hud_row_s0;
    logic [6:0] hud_col_s0;
    logic [8:0] hud_row_x80;
    logic [8:0] hud_addr_s0;
    logic [2:0] font_x_s0, font_y_s0;

    always_comb begin
        in_hud_s0  = 1'b0;
        hud_row_s0 = 2'd0;
        font_y_s0  = v_cnt[2:0];
        if (vo_s0 && v_cnt < 10'd16) begin
            in_hud_s0  = 1'b1;
            hud_row_s0 = v_cnt[3] ? 2'd1 : 2'd0;
        end else if (vo_s0 && v_cnt >= 10'd464 && v_cnt < 10'd480) begin
            in_hud_s0  = 1'b1;
            hud_row_s0 = v_cnt[3] ? 2'd3 : 2'd2;
        end
        hud_col_s0  = h_cnt[9:3];
        hud_row_x80 = ({7'b0, hud_row_s0} << 6) + ({7'b0, hud_row_s0} << 4);
        hud_addr_s0 = hud_row_x80 + {2'b0, hud_col_s0};
        font_x_s0   = h_cnt[2:0];
    end

    // Stage 1: registered character byte & coordinates aligned with FB BRAM
    logic [2:0] font_x_s1, font_y_s1;
    always_ff @(posedge clk) begin
        if (rst) begin
            in_hud_s1   <= 1'b0;
            font_x_s1   <= 3'd0;
            font_y_s1   <= 3'd0;
            hud_char_s1 <= 8'h20;
        end else begin
            in_hud_s1   <= in_hud_s0;
            font_x_s1   <= font_x_s0;
            font_y_s1   <= font_y_s0;
            hud_char_s1 <= hud_mem[hud_addr_s0];
        end
    end

    // Combinational font ROM lookup for Stage 2 output register
    logic [7:0] font_bits_s1;
    assign font_bits_s1 = font_rom[{hud_char_s1[6:0], font_y_s1}];
    assign font_px_s1   = font_bits_s1[3'd7 - font_x_s1];
endmodule

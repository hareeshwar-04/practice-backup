`timescale 1ns / 1ps

// Single-Bank 320x240 Byte Framebuffer (76,800 bytes in Block RAM)
// Option 1: 2x integer nearest-neighbor upscale to 640x480 @ 60 Hz.
// Keeps fb_dbl_en / fb_swap_req / fb_swap_pending ports for clean interface parity.
module vga_fb_mem (
    input  logic        clk,
    input  logic        rst,

    // CPU MMIO interface (0x1000_0000 .. 0x1001_2BFF)
    input  logic        fb_we,
    input  logic [16:0] fb_addr,
    input  logic [7:0]  fb_wdata,
    output logic [7:0]  fb_rdata,

    // Double-buffer control ports (unused in single-bank 320x240 Option 1)
    input  logic        vblank,
    input  logic        fb_dbl_en,
    input  logic        fb_swap_req,
    output logic        fb_swap_pending,

    // VGA scanout coordinates (Stage 0) -> Stage 1 pixel byte
    input  logic        vo_s0,
    input  logic [9:0]  h_cnt,
    input  logic [9:0]  v_cnt,
    output logic [7:0]  vga_fb_byte
);
    import luxcore_pkg::*;

    localparam int FB_SZ = FB_W * FB_H; // 76,800 bytes

    (* ram_style = "block" *) logic [7:0] fb_mem [0:FB_SZ-1];

    // Unused control inputs in single-bank mode
    logic unused_ctrl;
    assign unused_ctrl     = rst | vblank | fb_dbl_en | fb_swap_req;
    assign fb_swap_pending = 1'b0;

    // 2x integer nearest-neighbor upscale: fb_x = h_cnt[9:1], fb_y = v_cnt[8:1]
    // y * 320 + x = (y << 8) + (y << 6) + x (zero DSPs)
    logic [8:0]  fb_x;
    logic [7:0]  fb_y;
    logic [16:0] fb_y_x320;
    logic [16:0] vga_fb_addr;
    logic        fb_in_range;

    always_comb begin
        fb_x        = h_cnt[9:1];
        fb_y        = v_cnt[8:1];
        fb_y_x320   = ({9'b0, fb_y} << 8) + ({9'b0, fb_y} << 6);
        vga_fb_addr = (vo_s0 && fb_y < 8'(FB_H) && fb_x < 9'(FB_W))
                    ? (fb_y_x320 + {8'b0, fb_x})
                    : 17'd0;
        fb_in_range = (fb_addr < 17'(FB_SZ));
    end

    // Synchronous CPU port
    always_ff @(posedge clk) begin
        if (fb_we && fb_in_range) fb_mem[fb_addr] <= fb_wdata;
        fb_rdata <= fb_in_range ? fb_mem[fb_addr] : 8'd0;
    end

    // Synchronous VGA scanout port
    always_ff @(posedge clk) begin
        vga_fb_byte <= fb_mem[vga_fb_addr];
    end
endmodule

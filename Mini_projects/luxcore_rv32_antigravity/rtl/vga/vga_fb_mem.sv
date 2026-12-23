`timescale 1ns / 1ps

// Dual-Bank 160x120 Byte Framebuffer (2 x 19,200 bytes in Block RAM)
// - fb_dbl_en == 0: both CPU and VGA access bank 0 (shows live SW scanline sweep)
// - fb_dbl_en == 1: CPU writes back bank, VGA reads front bank,
//                   swap latches cleanly on rising vblank for tear-free 60 Hz output.
module vga_fb_mem (
    input  logic        clk,
    input  logic        rst,

    // CPU MMIO interface (0x1000_xxxx)
    input  logic        fb_we,
    input  logic [14:0] fb_addr,
    input  logic [7:0]  fb_wdata,
    output logic [7:0]  fb_rdata,

    // Double-buffer control & sync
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

    localparam int FB_SZ = FB_W * FB_H; // 19,200 bytes

    (* ram_style = "block" *) logic [7:0] fb_mem0 [0:FB_SZ-1];
    (* ram_style = "block" *) logic [7:0] fb_mem1 [0:FB_SZ-1];

    // Vsync-latched bank swap FSM
    logic vblank_d, front_bank, swap_pend_q;
    logic cpu_bank, vga_bank;
    logic cpu_bank_q, vga_bank_q;

    always_ff @(posedge clk) begin
        if (rst) begin
            vblank_d    <= 1'b0;
            front_bank  <= 1'b0;
            swap_pend_q <= 1'b0;
        end else begin
            vblank_d <= vblank;
            if (!fb_dbl_en) begin
                front_bank  <= 1'b0;
                swap_pend_q <= 1'b0;
            end else begin
                if (fb_swap_req)
                    swap_pend_q <= 1'b1;
                if (vblank && !vblank_d && (swap_pend_q || fb_swap_req)) begin
                    front_bank  <= ~front_bank;
                    swap_pend_q <= 1'b0;
                end
            end
        end
    end

    assign fb_swap_pending = swap_pend_q;
    assign cpu_bank        = fb_dbl_en ? ~front_bank : 1'b0;
    assign vga_bank        = fb_dbl_en ?  front_bank : 1'b0;

    // 4x integer nearest-neighbor upscale: fb_x = h_cnt[9:2], fb_y = v_cnt[8:2]
    // y * 160 + x = (y << 7) + (y << 5) + x (zero DSPs)
    logic [7:0]  fb_x;
    logic [6:0]  fb_y;
    logic [14:0] fb_y_x160;
    logic [14:0] vga_fb_addr;
    logic        fb_in_range;

    always_comb begin
        fb_x        = h_cnt[9:2];
        fb_y        = v_cnt[8:2];
        fb_y_x160   = ({8'b0, fb_y} << 7) + ({8'b0, fb_y} << 5);
        vga_fb_addr = (vo_s0 && fb_y < 7'(FB_H) && fb_x < 8'(FB_W))
                    ? (fb_y_x160 + {7'b0, fb_x})
                    : 15'd0;
        fb_in_range = (fb_addr < 15'(FB_SZ));
    end

    // Synchronous CPU port
    logic [7:0] fb_rdata0, fb_rdata1;
    always_ff @(posedge clk) begin
        if (fb_we && !cpu_bank && fb_in_range) fb_mem0[fb_addr] <= fb_wdata;
        if (fb_we &&  cpu_bank && fb_in_range) fb_mem1[fb_addr] <= fb_wdata;
        fb_rdata0  <= fb_in_range ? fb_mem0[fb_addr] : 8'd0;
        fb_rdata1  <= fb_in_range ? fb_mem1[fb_addr] : 8'd0;
        cpu_bank_q <= cpu_bank;
    end
    assign fb_rdata = cpu_bank_q ? fb_rdata1 : fb_rdata0;

    // Synchronous VGA scanout port
    logic [7:0] vga_fb_byte0, vga_fb_byte1;
    always_ff @(posedge clk) begin
        vga_fb_byte0 <= fb_mem0[vga_fb_addr];
        vga_fb_byte1 <= fb_mem1[vga_fb_addr];
        vga_bank_q   <= vga_bank;
    end
    assign vga_fb_byte = vga_bank_q ? vga_fb_byte1 : vga_fb_byte0;
endmodule

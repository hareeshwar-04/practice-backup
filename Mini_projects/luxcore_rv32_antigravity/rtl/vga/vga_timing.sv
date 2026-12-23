`timescale 1ns / 1ps

// Standard 640x480 @ 60 Hz VGA Timing Generator (25.0 MHz pixel clock)
// Total frame: 800 x 525, negative-polarity Hsync/Vsync.
module vga_timing (
    input  logic       clk,
    input  logic       rst,
    output logic [9:0] h_cnt,
    output logic [9:0] v_cnt,
    output logic       hs_s0,
    output logic       vs_s0,
    output logic       vo_s0,
    output logic       vblank
);
    localparam int H_DISP  = 640;
    localparam int H_FP    = 16;
    localparam int H_SYNC  = 96;
    localparam int H_BP    = 48;
    localparam int H_TOTAL = H_DISP + H_FP + H_SYNC + H_BP; // 800

    localparam int V_DISP  = 480;
    localparam int V_FP    = 10;
    localparam int V_SYNC  = 2;
    localparam int V_BP    = 33;
    localparam int V_TOTAL = V_DISP + V_FP + V_SYNC + V_BP; // 525

    always_ff @(posedge clk) begin
        if (rst) begin
            h_cnt <= 10'd0;
            v_cnt <= 10'd0;
        end else if (h_cnt == 10'(H_TOTAL - 1)) begin
            h_cnt <= 10'd0;
            v_cnt <= (v_cnt == 10'(V_TOTAL - 1)) ? 10'd0 : (v_cnt + 10'd1);
        end else begin
            h_cnt <= h_cnt + 10'd1;
        end
    end

    always_comb begin
        vblank = (v_cnt >= 10'(V_DISP));
        hs_s0  = ~((h_cnt >= 10'(H_DISP + H_FP)) && (h_cnt < 10'(H_DISP + H_FP + H_SYNC)));
        vs_s0  = ~((v_cnt >= 10'(V_DISP + V_FP)) && (v_cnt < 10'(V_DISP + V_FP + V_SYNC)));
        vo_s0  = (h_cnt < 10'(H_DISP)) && (v_cnt < 10'(V_DISP));
    end
endmodule

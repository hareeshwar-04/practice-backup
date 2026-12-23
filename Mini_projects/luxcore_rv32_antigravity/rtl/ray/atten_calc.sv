`timescale 1ns / 1ps

// Distance-Squared Falloff LUT & Saturating Attenuation Calculator
// - Computes unsigned d_sq = |x2 - x1|^2 + |y2 - y1|^2 in pixel space
// - Reads 1024 x 8-bit synchronous INV_D2_LUT ROM indexed by min(d_sq >> 4, 1023)
// - Returns max(0, lut_rdata - penalty_acc)
module atten_calc #(
    parameter string LUT_FILE = "inv_d2_lut.mem"
) (
    input  logic        clk,
    input  logic [7:0]  x1,
    input  logic [7:0]  y1,
    input  logic [7:0]  x2,
    input  logic [7:0]  y2,
    input  logic [15:0] penalty_acc,
    output logic [7:0]  atten_out
);
    localparam logic [12:0] LUT_MAX_IDX = 13'd1023;

    // Unsigned endpoint deltas avoid unnecessary signed width expansion
    logic [7:0]  abs_dx;
    logic [7:0]  abs_dy;
    logic [15:0] dx_sq;
    logic [15:0] dy_sq;
    logic [16:0] d_sq;
    logic [12:0] d_sq_sh;
    logic [9:0]  lut_addr;

    always_comb begin
        abs_dx   = (x2 >= x1) ? (x2 - x1) : (x1 - x2);
        abs_dy   = (y2 >= y1) ? (y2 - y1) : (y1 - y2);
        dx_sq    = abs_dx * abs_dx;
        dy_sq    = abs_dy * abs_dy;
        d_sq     = {1'b0, dx_sq} + {1'b0, dy_sq};
        d_sq_sh  = d_sq[16:4];
        lut_addr = (d_sq_sh > LUT_MAX_IDX) ? 10'd1023 : d_sq_sh[9:0];
    end

    // 1024 x 8-bit synchronous falloff ROM (Block RAM)
    (* rom_style = "block" *) logic [7:0] inv_d2_lut [0:1023];
    initial begin
        $readmemh(LUT_FILE, inv_d2_lut);
    end

    logic [7:0] lut_rdata;
    always_ff @(posedge clk) begin
        lut_rdata <= inv_d2_lut[lut_addr];
    end

    // Saturating attenuation subtraction
    always_comb begin
        if ({8'b0, lut_rdata} > penalty_acc)
            atten_out = lut_rdata - penalty_acc[7:0];
        else
            atten_out = 8'd0;
    end
endmodule

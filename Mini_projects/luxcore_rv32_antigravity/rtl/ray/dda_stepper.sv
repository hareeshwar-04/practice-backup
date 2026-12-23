`timescale 1ns / 1ps

// Purely Combinational Integer Supercover Bresenham/DDA Next-Step Calculator
// Operates in 160x120 pixel space for both RAY.ATTEN and RAY.DIST.
module dda_stepper (
    input  logic signed [9:0]  cur_x,
    input  logic signed [9:0]  cur_y,
    input  logic signed [9:0]  d_abs_x,
    input  logic signed [9:0]  d_abs_y,
    input  logic signed [1:0]  step_sx,
    input  logic signed [1:0]  step_sy,
    input  logic signed [11:0] err,

    output logic               do_sx,
    output logic               do_sy,
    output logic signed [9:0]  nxt_x,
    output logic signed [9:0]  nxt_y,
    output logic signed [11:0] nxt_err,
    output logic               nxt_oob
);
    import luxcore_pkg::*;

    localparam logic signed [9:0] MAX_X = 10'(FB_W);
    localparam logic signed [9:0] MAX_Y = 10'(FB_H);

    // Descriptive intermediate wires (no deeply nested inline casts)
    logic signed [12:0] err_x2;
    logic signed [12:0] neg_dy_ext;
    logic signed [12:0] pos_dx_ext;
    logic signed [9:0]  sx_ext;
    logic signed [9:0]  sy_ext;
    logic signed [11:0] err_delta_x;
    logic signed [11:0] err_delta_y;

    always_comb begin
        err_x2     = {err[11], err} <<< 1;
        neg_dy_ext = -$signed({3'b0, d_abs_y});
        pos_dx_ext =  $signed({3'b0, d_abs_x});

        do_sx = (err_x2 > neg_dy_ext);
        do_sy = (err_x2 < pos_dx_ext);

        sx_ext = {{8{step_sx[1]}}, step_sx};
        sy_ext = {{8{step_sy[1]}}, step_sy};

        nxt_x = do_sx ? (cur_x + sx_ext) : cur_x;
        nxt_y = do_sy ? (cur_y + sy_ext) : cur_y;

        err_delta_x = do_sx ? -$signed({2'b0, d_abs_y}) : 12'sd0;
        err_delta_y = do_sy ?  $signed({2'b0, d_abs_x}) : 12'sd0;
        nxt_err     = err + err_delta_x + err_delta_y;

        nxt_oob = (nxt_x < 10'sd0) || (nxt_x >= MAX_X) ||
                  (nxt_y < 10'sd0) || (nxt_y >= MAX_Y);
    end
endmodule

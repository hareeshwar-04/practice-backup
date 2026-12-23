`timescale 1ns / 1ps

// Purely Combinational Integer Supercover Bresenham/DDA Next-Step Calculator
// Operates in 320x240 pixel space for both RAY.ATTEN and RAY.DIST.
module dda_stepper (
    input  logic signed [10:0] cur_x,
    input  logic signed [10:0] cur_y,
    input  logic signed [10:0] d_abs_x,
    input  logic signed [10:0] d_abs_y,
    input  logic signed [1:0]  step_sx,
    input  logic signed [1:0]  step_sy,
    input  logic signed [12:0] err,

    output logic               do_sx,
    output logic               do_sy,
    output logic signed [10:0] nxt_x,
    output logic signed [10:0] nxt_y,
    output logic signed [12:0] nxt_err,
    output logic               nxt_oob
);
    import luxcore_pkg::*;

    localparam logic signed [10:0] MAX_X = 11'(FB_W);
    localparam logic signed [10:0] MAX_Y = 11'(FB_H);

    logic signed [13:0] err_x2;
    logic signed [13:0] neg_dy_ext;
    logic signed [13:0] pos_dx_ext;
    logic signed [10:0] sx_ext;
    logic signed [10:0] sy_ext;
    logic signed [12:0] err_delta_x;
    logic signed [12:0] err_delta_y;

    always_comb begin
        err_x2     = {err[12], err} <<< 1;
        neg_dy_ext = -$signed({3'b0, d_abs_y});
        pos_dx_ext =  $signed({3'b0, d_abs_x});

        do_sx = (err_x2 > neg_dy_ext);
        do_sy = (err_x2 < pos_dx_ext);

        sx_ext = {{9{step_sx[1]}}, step_sx};
        sy_ext = {{9{step_sy[1]}}, step_sy};

        nxt_x = do_sx ? (cur_x + sx_ext) : cur_x;
        nxt_y = do_sy ? (cur_y + sy_ext) : cur_y;

        err_delta_x = do_sx ? -$signed({2'b0, d_abs_y}) : 13'sd0;
        err_delta_y = do_sy ?  $signed({2'b0, d_abs_x}) : 13'sd0;
        nxt_err     = err + err_delta_x + err_delta_y;

        nxt_oob = (nxt_x < 11'sd0) || (nxt_x >= MAX_X) ||
                  (nxt_y < 11'sd0) || (nxt_y >= MAX_Y);
    end
endmodule

`timescale 1ns/1ps

module matrix_multiplier_8bit
(
    input  logic        clk,
    input  logic        rst,
    input  logic [7:0]  a00, a01, a10, a11,
    input  logic [7:0]  b00, b01, b10, b11,
    output logic [15:0] c00, c01, c10, c11
);

    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            c00 <= 16'd0;
            c01 <= 16'd0;
            c10 <= 16'd0;
            c11 <= 16'd0;
        end
        else
        begin
            c00 <= (a00 * b00) + (a01 * b10);
            c01 <= (a00 * b01) + (a01 * b11);
            c10 <= (a10 * b00) + (a11 * b10);
            c11 <= (a10 * b01) + (a11 * b11);
        end
    end

endmodule

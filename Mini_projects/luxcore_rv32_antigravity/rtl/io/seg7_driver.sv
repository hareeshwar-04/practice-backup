`timescale 1ns / 1ps

// Multiplexed Active-Low 4-Digit Hex 7-Segment Display Driver (Basys 3)
module seg7_driver #(
    parameter int SEG_MUX_BIT = 14 // 25 MHz / 2^16 ~ 381 Hz per digit
) (
    input  logic        clk,
    input  logic        rst,
    input  logic [15:0] val,
    output logic [6:0]  seg,
    output logic        dp,
    output logic [3:0]  an
);
    logic [SEG_MUX_BIT+1:0] mux_cnt;
    logic [1:0]             seg_sel;
    logic [3:0]             nib;

    always_ff @(posedge clk) begin
        if (rst) mux_cnt <= '0;
        else     mux_cnt <= mux_cnt + 1'b1;
    end

    assign seg_sel = mux_cnt[SEG_MUX_BIT+1:SEG_MUX_BIT];
    assign dp      = 1'b1; // active-low decimal point off

    always_comb begin
        an          = 4'b1111;
        an[seg_sel] = 1'b0;
        nib         = val[seg_sel*4 +: 4];
        case (nib)
            4'h0:    seg = 7'b1000000;
            4'h1:    seg = 7'b1111001;
            4'h2:    seg = 7'b0100100;
            4'h3:    seg = 7'b0110000;
            4'h4:    seg = 7'b0011001;
            4'h5:    seg = 7'b0010010;
            4'h6:    seg = 7'b0000010;
            4'h7:    seg = 7'b1111000;
            4'h8:    seg = 7'b0000000;
            4'h9:    seg = 7'b0010000;
            4'hA:    seg = 7'b0001000;
            4'hB:    seg = 7'b0000011;
            4'hC:    seg = 7'b1000110;
            4'hD:    seg = 7'b0100001;
            4'hE:    seg = 7'b0000110;
            default: seg = 7'b0001110;
        endcase
    end
endmodule

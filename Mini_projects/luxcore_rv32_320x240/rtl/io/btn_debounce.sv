`timescale 1ns / 1ps

// Single-Channel 2-FF Synchronizer + Push-Button Debouncer
module btn_debounce #(
    parameter int DEBOUNCE_CYCLES = 250_000
) (
    input  logic clk,
    input  logic rst,
    input  logic btn_in,
    output logic btn_out
);
    localparam int DB_W = (DEBOUNCE_CYCLES > 1) ? $clog2(DEBOUNCE_CYCLES + 1) : 1;

    logic            s1, s2;
    logic [DB_W-1:0] cnt;

    always_ff @(posedge clk) begin
        if (rst) begin
            s1      <= 1'b0;
            s2      <= 1'b0;
            btn_out <= 1'b0;
            cnt     <= '0;
        end else begin
            s1 <= btn_in;
            s2 <= s1;
            if (s2 == btn_out) begin
                cnt <= '0;
            end else if (cnt >= DB_W'(DEBOUNCE_CYCLES - 1)) begin
                btn_out <= s2;
                cnt     <= '0;
            end else begin
                cnt <= cnt + 1'b1;
            end
        end
    end
endmodule

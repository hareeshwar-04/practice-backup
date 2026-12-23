`timescale 1ns / 1ps

// 8N1 UART Transmitter (default 115200 baud @ 25 MHz)
module uart_tx #(
    parameter int CLK_HZ    = 25_000_000,
    parameter int BAUD_RATE = 115_200
) (
    input  logic       clk,
    input  logic       rst,
    input  logic       tx_start,
    input  logic [7:0] tx_data,
    output logic       tx_busy,
    output logic       tx_line
);
    localparam int CLKS_PER_BIT = CLK_HZ / BAUD_RATE;
    localparam int CNT_W        = $clog2(CLKS_PER_BIT + 1);

    logic [9:0]       tx_shift;
    logic [3:0]       tx_bit;
    logic [CNT_W-1:0] tx_cnt;

    assign tx_line = tx_shift[0];

    always_ff @(posedge clk) begin
        if (rst) begin
            tx_busy  <= 1'b0;
            tx_shift <= 10'h3FF;
            tx_bit   <= 4'd0;
            tx_cnt   <= '0;
        end else if (!tx_busy) begin
            if (tx_start) begin
                tx_shift <= {1'b1, tx_data, 1'b0}; // stop, data[7:0], start
                tx_bit   <= 4'd0;
                tx_cnt   <= '0;
                tx_busy  <= 1'b1;
            end
        end else if (tx_cnt == CNT_W'(CLKS_PER_BIT - 1)) begin
            tx_cnt   <= '0;
            tx_shift <= {1'b1, tx_shift[9:1]};
            if (tx_bit == 4'd9) tx_busy <= 1'b0;
            else                tx_bit  <= tx_bit + 4'd1;
        end else begin
            tx_cnt <= tx_cnt + 1'b1;
        end
    end
endmodule

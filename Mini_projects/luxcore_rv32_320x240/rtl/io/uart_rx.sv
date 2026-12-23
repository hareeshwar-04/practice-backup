`timescale 1ns / 1ps

// 8N1 UART Receiver with 2-FF Synchronizer (default 115200 baud @ 25 MHz)
// Verifies stop bit is high before latching rx_data and pulsing rx_valid.
module uart_rx #(
    parameter int CLK_HZ    = 25_000_000,
    parameter int BAUD_RATE = 115_200
) (
    input  logic       clk,
    input  logic       rst,
    input  logic       rx_line,
    input  logic       rx_read_clr,
    output logic [7:0] rx_data,
    output logic       rx_valid
);
    localparam int CLKS_PER_BIT = CLK_HZ / BAUD_RATE;
    localparam int CNT_W        = $clog2(CLKS_PER_BIT + 1);

    logic             rx_s1, rx_s2;
    logic             rx_active;
    logic [3:0]       rx_bit;
    logic [CNT_W-1:0] rx_cnt;
    logic [7:0]       rx_shift;

    always_ff @(posedge clk) begin
        if (rst) begin
            rx_s1     <= 1'b1;
            rx_s2     <= 1'b1;
            rx_active <= 1'b0;
            rx_valid  <= 1'b0;
            rx_bit    <= 4'd0;
            rx_cnt    <= '0;
            rx_shift  <= 8'd0;
            rx_data   <= 8'd0;
        end else begin
            rx_s1 <= rx_line;
            rx_s2 <= rx_s1;

            if (rx_read_clr) rx_valid <= 1'b0;

            if (!rx_active) begin
                if (!rx_s2) begin // start bit falling edge
                    rx_active <= 1'b1;
                    rx_cnt    <= CNT_W'(CLKS_PER_BIT / 2);
                    rx_bit    <= 4'd0;
                end
            end else if (rx_cnt == CNT_W'(CLKS_PER_BIT - 1)) begin
                rx_cnt <= '0;
                if (rx_bit == 4'd0) begin
                    if (!rx_s2) rx_bit    <= 4'd1; // start bit confirmed low
                    else        rx_active <= 1'b0;
                end else if (rx_bit <= 4'd8) begin
                    rx_shift <= {rx_s2, rx_shift[7:1]};
                    rx_bit   <= rx_bit + 4'd1;
                end else begin
                    if (rx_s2 == 1'b1) begin // verify stop bit high (no framing error)
                        rx_data  <= rx_shift;
                        rx_valid <= 1'b1;
                    end
                    rx_active <= 1'b0;
                end
            end else begin
                rx_cnt <= rx_cnt + 1'b1;
            end
        end
    end
endmodule

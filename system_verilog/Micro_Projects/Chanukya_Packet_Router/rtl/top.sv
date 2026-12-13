`timescale 1ns/1ps

module packet_router_1x4 (
    input  logic       clk,
    input  logic       rst,
    input  logic       pkt_valid,
    input  logic       pkt_corrupt,
    input  logic       pkt_prio,
    input  logic [9:0] pkt_in,

    output logic [7:0] port0_out,
    output logic [7:0] port1_out,
    output logic [7:0] port2_out,
    output logic [7:0] port3_out,
    output logic [3:0] valid_out,
    output logic       prio_active,
    output logic       drop_err
);

    logic [1:0] dest_addr;
    logic [7:0] payload;

    assign dest_addr = pkt_in[9:8];
    assign payload   = pkt_in[7:0];

    always_ff @(posedge clk) begin
        if (rst) begin
            port0_out   <= 8'h00;
            port1_out   <= 8'h00;
            port2_out   <= 8'h00;
            port3_out   <= 8'h00;
            valid_out   <= 4'b0000;
            prio_active <= 1'b0;
            drop_err    <= 1'b0;
        end
        else if (pkt_valid) begin
            if (pkt_corrupt) begin
                valid_out   <= 4'b0000;
                prio_active <= 1'b0;
                drop_err    <= 1'b1;
            end
            else begin
                drop_err    <= 1'b0;
                prio_active <= pkt_prio;
                case (dest_addr)
                    2'b00: begin
                        port0_out <= payload;
                        valid_out <= 4'b0001;
                    end
                    2'b01: begin
                        port1_out <= payload;
                        valid_out <= 4'b0010;
                    end
                    2'b10: begin
                        port2_out <= payload;
                        valid_out <= 4'b0100;
                    end
                    2'b11: begin
                        port3_out <= payload;
                        valid_out <= 4'b1000;
                    end
                    default: begin
                        valid_out <= 4'b0000;
                    end
                endcase
            end
        end
        else begin
            valid_out   <= 4'b0000;
            prio_active <= 1'b0;
            drop_err    <= 1'b0;
        end
    end

endmodule

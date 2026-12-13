`timescale 1ns/1ps

module tea_encryption_core
(
    input  logic        clk,
    input  logic        rst,
    input  logic        start,
    input  logic [63:0] plaintext,
    input  logic [127:0] key,
    output logic        ready,
    output logic [63:0] ciphertext,
    output logic        busy
);

    // Standard TEA Golden Ratio Delta Constant (2^32 / phi)
    localparam logic [31:0] DELTA = 32'h9E3779B9;

    typedef enum logic [1:0] {
        S_IDLE    = 2'b00,
        S_COMPUTE = 2'b01,
        S_DONE    = 2'b10
    } state_t;

    state_t state;

    logic [31:0] v0, v1;
    logic [31:0] k0, k1, k2, k3;
    logic [31:0] sum;
    logic [4:0]  round_cnt;

    // Combinational round calculations
    logic [31:0] sum_next;
    logic [31:0] v0_next;
    logic [31:0] v1_next;

    assign sum_next = sum + DELTA;
    assign v0_next  = v0 + (((v1 << 4) + k0) ^ (v1 + sum_next) ^ ((v1 >> 5) + k1));
    assign v1_next  = v1 + (((v0_next << 4) + k2) ^ (v0_next + sum_next) ^ ((v0_next >> 5) + k3));

    assign busy = (state != S_IDLE);

    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            state      <= S_IDLE;
            ready      <= 1'b0;
            ciphertext <= 64'd0;
            v0         <= 32'd0;
            v1         <= 32'd0;
            k0         <= 32'd0;
            k1         <= 32'd0;
            k2         <= 32'd0;
            k3         <= 32'd0;
            sum        <= 32'd0;
            round_cnt  <= 5'd0;
        end
        else
        begin
            case (state)
                S_IDLE:
                begin
                    ready <= 1'b0;
                    if (start)
                    begin
                        v0        <= plaintext[63:32];
                        v1        <= plaintext[31:0];
                        k0        <= key[127:96];
                        k1        <= key[95:64];
                        k2        <= key[63:32];
                        k3        <= key[31:0];
                        sum       <= 32'd0;
                        round_cnt <= 5'd0;
                        state     <= S_COMPUTE;
                    end
                end

                S_COMPUTE:
                begin
                    sum <= sum_next;
                    v0  <= v0_next;
                    v1  <= v1_next;
                    if (round_cnt == 5'd31)
                    begin
                        state <= S_DONE;
                    end
                    else
                    begin
                        round_cnt <= round_cnt + 5'd1;
                    end
                end

                S_DONE:
                begin
                    ready      <= 1'b1;
                    ciphertext <= {v0, v1};
                    state      <= S_IDLE;
                end

                default:
                begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

endmodule

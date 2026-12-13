`timescale 1ns/1ps

module fir_filter
#(
    parameter int NUM_TAPS    = 8,
    parameter int DATA_WIDTH  = 16,
    parameter int COEFF_WIDTH = 16,
    parameter int OUT_WIDTH   = 35
)
(
    input  logic                             clk,
    input  logic                             rst,
    input  logic                             i_valid,
    output logic                             i_ready,
    input  logic signed [DATA_WIDTH-1:0]     i_data,
    output logic                             o_valid,
    input  logic                             o_ready,
    output logic signed [OUT_WIDTH-1:0]      o_data
);

    // Symmetric 8-tap low-pass FIR filter coefficients
    localparam logic signed [COEFF_WIDTH-1:0] H_COEFF [0:NUM_TAPS-1] = '{
        -16'sd85,
        -16'sd375,
         16'sd1585,
         16'sd7066,
         16'sd7066,
         16'sd1585,
        -16'sd375,
        -16'sd85
    };

    // Ready handshake (always ready to accept new samples when unreset)
    assign i_ready = ~rst;

    // Shift register delay line for incoming samples (Cycle 1)
    logic signed [DATA_WIDTH-1:0] sample_delay [0:NUM_TAPS-1];

    // Pipeline Stage 1: Multiplication products (Cycle 2, 32 bits)
    logic signed [DATA_WIDTH+COEFF_WIDTH-1:0] mult_reg [0:NUM_TAPS-1];

    // Pipeline Stage 2: Adder tree first level (Cycle 3, 4 pairwise sums, 33 bits)
    logic signed [DATA_WIDTH+COEFF_WIDTH:0] stage1_reg [0:3];

    // Pipeline Stage 3: Adder tree second level (Cycle 4, 2 pairwise sums, 34 bits)
    logic signed [DATA_WIDTH+COEFF_WIDTH+1:0] stage2_reg [0:1];

    // Pipeline Stage 4: Final accumulated output register (Cycle 5, 35 bits)
    logic signed [OUT_WIDTH-1:0] stage3_reg;

    // Valid signal pipeline shift register (5 clock cycles latency)
    logic [4:0] valid_pipe;

    // Shift Register Delay Line (Cycle 1)
    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            for (int i = 0; i < NUM_TAPS; i++)
            begin
                sample_delay[i] <= '0;
            end
        end
        else if (i_valid && i_ready)
        begin
            sample_delay[0] <= i_data;
            for (int i = 1; i < NUM_TAPS; i++)
            begin
                sample_delay[i] <= sample_delay[i-1];
            end
        end
    end

    // Pipeline Stage 1: Multipliers (Cycle 2)
    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            for (int i = 0; i < NUM_TAPS; i++)
            begin
                mult_reg[i] <= '0;
            end
        end
        else
        begin
            for (int i = 0; i < NUM_TAPS; i++)
            begin
                mult_reg[i] <= sample_delay[i] * H_COEFF[i];
            end
        end
    end

    // Pipeline Stage 2: Adder Tree Level 1 (Cycle 3, 4 partial sums)
    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            stage1_reg[0] <= '0;
            stage1_reg[1] <= '0;
            stage1_reg[2] <= '0;
            stage1_reg[3] <= '0;
        end
        else
        begin
            stage1_reg[0] <= mult_reg[0] + mult_reg[1];
            stage1_reg[1] <= mult_reg[2] + mult_reg[3];
            stage1_reg[2] <= mult_reg[4] + mult_reg[5];
            stage1_reg[3] <= mult_reg[6] + mult_reg[7];
        end
    end

    // Pipeline Stage 3: Adder Tree Level 2 (Cycle 4, 2 partial sums)
    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            stage2_reg[0] <= '0;
            stage2_reg[1] <= '0;
        end
        else
        begin
            stage2_reg[0] <= stage1_reg[0] + stage1_reg[1];
            stage2_reg[1] <= stage1_reg[2] + stage1_reg[3];
        end
    end

    // Pipeline Stage 4: Adder Tree Level 3 (Cycle 5, Final sum registered)
    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            stage3_reg <= '0;
        end
        else
        begin
            stage3_reg <= stage2_reg[0] + stage2_reg[1];
        end
    end

    // Valid Pipeline Tracker (5-stage delay to align with stage3_reg)
    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            valid_pipe <= 5'b00000;
        end
        else
        begin
            valid_pipe <= {valid_pipe[3:0], (i_valid && i_ready)};
        end
    end

    // Output assignments
    assign o_valid = valid_pipe[4];
    assign o_data  = stage3_reg;

endmodule

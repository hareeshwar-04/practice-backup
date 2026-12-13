module eigen_mac #(
    parameter int PARALLEL_MACS = 16,
    parameter int ACC_WIDTH    = 10 + 16 + $clog2(4096), // 38 bits
    parameter int EIGEN_FACES  = 20
) (
    input  logic                                clk,
    input  logic                                reset,
    input  logic                                in_valid,
    input  logic signed [PARALLEL_MACS-1:0][9:0]  centred_pixels, // 2D packed slice format
    input  logic signed [PARALLEL_MACS-1:0][15:0] weights,       // 2D packed slice format
    output logic signed [ACC_WIDTH-1:0]         acc [EIGEN_FACES], // Directly passing 2D array!
    output logic                                out_valid
);

// Internal signals
logic signed [25:0] parallel_products [PARALLEL_MACS]; 
logic signed [ACC_WIDTH-1:0] sops; 
logic signed [ACC_WIDTH-1:0] acc_reg [EIGEN_FACES]; 

logic [8:0] acc_counter; 
logic [$clog2(EIGEN_FACES):0] acc_idx; 

// Assign output directly to internal array
assign acc = acc_reg;

// Parallel Multipliers
genvar g;
generate
    for (g = 0; g < PARALLEL_MACS; g++) begin : mult_gen
        assign parallel_products[g] = $signed (centred_pixels[g])* $signed (weights[g]);
    end
endgenerate

// Combinational Adder Tree / Chain
always_comb begin
    sops = '0;
    for (int j = 0; j < PARALLEL_MACS; j++) begin
        sops += parallel_products[j];
    end
end

// Sequential Control & Accumulation
always_ff @(posedge clk or posedge reset) begin
    if (reset) begin
        out_valid   <= 1'b0;
        acc_counter <= '0;
        acc_idx     <= '0;
        acc_reg     <= '{default: '0}; // Single line reset for array!
    end
    else if (in_valid) begin
        if (acc_idx == EIGEN_FACES) begin
            out_valid <= 1'b1; 
        end
        else begin
            out_valid <= 1'b0;
            
            acc_reg[acc_idx] <= acc_reg[acc_idx] + sops;
            
            if (acc_counter == (4096/PARALLEL_MACS) - 1) begin  
                acc_idx     <= acc_idx + 1'b1;
                acc_counter <= '0; 
            end
            else begin
                acc_counter <= acc_counter + 1'b1;
            end
        end
    end
    else begin
        out_valid <= (acc_idx == EIGEN_FACES);
    end
end

endmodule
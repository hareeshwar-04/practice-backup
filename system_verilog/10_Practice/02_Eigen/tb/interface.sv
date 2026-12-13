`ifndef INTERFACE_SV
`define INTERFACE_SV


    parameter int PARALLEL_MACS = 16;
    parameter int ACC_WIDTH    = 10 + 16 + $clog2(4096); // 38 bits
    parameter int EIGEN_FACES  = 20;

interface eigen_if (input logic clk);
    

    logic                                reset;
    logic                                in_valid;
    logic signed [PARALLEL_MACS-1:0][9:0]  centred_pixels; // 2D packed slice format
    logic signed [PARALLEL_MACS-1:0][15:0] weights;       // 2D packed slice format
    logic signed [ACC_WIDTH-1:0]         acc [EIGEN_FACES]; // Directly passing 2D array
    logic                                out_valid;

endinterface

`endif

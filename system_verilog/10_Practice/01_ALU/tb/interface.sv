`ifndef INTERFACE_SV
`define INTERFACE_SV

`include "tb_pkg.sv"

interface alu_if  ( input logic clk);
    import tb_pkg::*;

      logic                 rst;

      logic [WIDTH-1:0]     a;
      logic [WIDTH-1:0]     b;
      logic [2:0]           opcode;

     logic [WIDTH-1:0]     result;
     logic                 carry;
     logic                 zero , valid;
endinterface

`endif

`ifndef TB_PKG_SV
`define TB_PKG_SV
package tb_pkg;
    parameter int PARALLEL_MACS = 16;
    parameter int ACC_WIDTH    = 10 + 16 + $clog2(4096); // 38 bits
    parameter int EIGEN_FACES  = 20;

    `include "transaction.sv"
    `include "generator.sv"
    `include "driver.sv"
    `include "monitor.sv"
    `include "scoreboard.sv"
    `include "environment.sv"
endpackage

`include "interface.sv"

`endif

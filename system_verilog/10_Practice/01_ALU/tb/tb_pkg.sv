`ifndef TB_PKG_SV
`define TB_PKG_SV

package tb_pkg;
    parameter int WIDTH = 8;

    `include "transaction.sv"
    `include "generator.sv"
    `include "driver.sv"
    `include "monitor.sv"
    `include "scoreboard.sv"
    `include "environment.sv"
endpackage

`include "interface.sv"

`endif
`include "tb_pkg.sv"
import tb_pkg::*;

module top_tb;
    logic clk;
    alu_if inf(clk);

    int count;

    alu dut (
        .clk    (inf.clk),
        .rst    (inf.rst),
        .a      (inf.a),
        .b      (inf.b),
        .opcode (inf.opcode),
        .result (inf.result),
        .carry  (inf.carry),
        .zero   (inf.zero),
        .valid  (inf.valid)
    );

    environment env;

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    initial begin
        count = 100;
        env = new(inf, count);
        $display("----------------------------");
        $display("Verification of ALU started");
        env.run();
        $display("------------------------------");
        $display("Verification of ALU Completed");
    end

endmodule
`include "tb_pkg.sv"
import tb_pkg::*;

module top_tb;
    logic clk;
    eigen_if inf(clk);

    eigen_mac dut (
    .clk            (inf.clk),
    .reset          (inf.reset),
    .in_valid       (inf.in_valid),
    .centred_pixels (inf.centred_pixels),
    .weights        (inf.weights),
    .acc            (inf.acc),
    .out_valid      (inf.out_valid)
);

initial begin
    clk = 0;
end

always #20 clk = ~clk;

initial begin
    int count = 2000;
    environment env;
    env= new(inf , count);
    $display ("------------------------------");
    $display ("Verification has been started");
    $display ("------------------------------");
    env.run();
    $display ("------------------------------");
    $display ("Verification has been Completed");
    $display ("------------------------------");
    
end

endmodule
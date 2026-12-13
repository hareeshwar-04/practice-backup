

module tb_gf_inverse;

logic clk , rst , valid ;
logic [7:0] a ;
logic  [7:0] a_inv;
logic  ready;

gf_inverse dut (clk , rst , valid , a , a_inv , ready);
always #5 clk = ~clk;

initial begin
   clk=0; rst = 1; valid = 0 ;
   #5 a = 8'd125;
   #5 valid = 1;
   #2 rst = 0;
   #10 valid = 0;
end

always begin
    
    @ (posedge clk);
    $display (" %0h " , a_inv);

    #200 $finish;

end

endmodule
module tb_sbox ;
    logic clk , rst , valid ;
    logic [ 7:0] ip_byte , op_byte;

sbox dut (clk , rst , valid , ip_byte , op_byte);
always #5  clk = ~clk;
initial begin
    rst = 1; clk = 0; $monitor ("SBOX OUTPUT VALUE IS %02h" , op_byte) ;
    #10 rst = 0;
    valid = 1;  ip_byte = 8'hAB;
    #10 ip_byte =8'h10;
end

endmodule
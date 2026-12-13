module test;
mailbox mbx;
bit clk = 0;
always #5 clk = ~clk;
int a;
initial begin
    mbx = new();
    @(posedge clk);
    $display("%0t before mailbox put",$time);
    mbx.put(10);
    $display("%0t after mailbox put and before get",$time);
    mbx.get(a);
    $display("%0t after mailbox get",$time);
    @(posedge clk);
    $display("%0t after psoedge",$time);

    $finish;
end

endmodule

module transaction;

task print_axi_stream ( input logic [31:0] tdata ,
                    input logic tvalid ,
                    input logic tready,
                    input logic tlast
                );

 #20
 $display("%0t",$time); 

endtask

initial begin
    print_axi_stream (32'h23 , 1'b0 , 1'b0 , 1'b0);
end
endmodule
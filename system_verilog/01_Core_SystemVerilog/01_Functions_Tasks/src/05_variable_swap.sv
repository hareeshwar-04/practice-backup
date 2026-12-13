module variable_swap;
logic [7:0] a,b;

task automatic swap(ref logic [7 : 0] x ,ref logic [7:0] y);
    logic [7:0] temp;
    temp = x;
    x = y;
    y = temp;


endtask

initial begin
    a = 233;
    b=145;
    swap ( a , b );
    $display (" a = %0d , b = %0d", a , b);
end

endmodule
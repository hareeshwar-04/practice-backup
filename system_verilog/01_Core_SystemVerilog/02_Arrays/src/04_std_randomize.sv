module std_rand;

logic [7:0] data [31 : 0];

initial begin
    std::randomize (data);
    foreach (data[i]) $display("%0d",data[i]);
end


endmodule

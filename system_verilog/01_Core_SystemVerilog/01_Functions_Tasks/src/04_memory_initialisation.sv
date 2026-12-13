module memory_initialisation;


task automatic init_weight_ram (ref logic [7:0] mem [255:0]) ;


foreach (mem[i]) begin
    mem[i] = i;
    $display ("mem[%0d]=%0d",i,mem[i]);
end

endtask

initial begin
    logic [7:0] data [255:0];
    init_weight_ram (data);
end
endmodule
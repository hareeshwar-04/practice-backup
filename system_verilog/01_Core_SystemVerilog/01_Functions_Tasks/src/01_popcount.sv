module popcount;



function int count_ones (input logic [31:0] data);

    int count;
    count = 0;
    foreach (data[i]) begin
        
        if(data[i]) count ++;
        

    end
    return count;
endfunction

int pc;

initial begin
    pc = count_ones (32'h65747ab7);

    $display ("The popcount is %0d",pc);
    $finish;
end







endmodule
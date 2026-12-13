module bit_reversal;

function logic [31:0] reverse_bits (input logic [7:0] data);

logic [7:0] rev_data;

foreach(data[i]) begin
    rev_data[i] = data [7 - i];

end

return rev_data;

endfunction

initial begin
    $display ("inverted bits are  %0b", reverse_bits (8'b01001001));
    $finish;

end





endmodule

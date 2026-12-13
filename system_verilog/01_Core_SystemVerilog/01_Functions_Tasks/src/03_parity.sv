module parity;
 import utility_pkg::*;

initial begin 

    if (popcount( 8'b10110111) % 2 == 0) $display ("Even parity");
    else $display ("Odd parity");
        $finish;
end
    
    



endmodule
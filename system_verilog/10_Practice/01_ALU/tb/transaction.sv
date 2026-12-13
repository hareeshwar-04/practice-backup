`include "tb_pkg.sv"

class transaction;

    rand bit rst;
    rand bit [WIDTH - 1 : 0] a;
    rand bit [WIDTH - 1 : 0] b;
    rand bit [2 : 0]         opcode;
    constraint opcode_con{
        opcode inside {[0:6]};
    }

    
    logic [WIDTH-1:0]   result;
    logic               carry;
    logic               zero , valid;
    static int ID = 0;
   
    function void display(string tag);
        $display("[%0s][%0d] rst =%0d ,opcode = %0d , a = %0d b = %0d", tag,ID, rst ,opcode , a , b);
    endfunction
endclass

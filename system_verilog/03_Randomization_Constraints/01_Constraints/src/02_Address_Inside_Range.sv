class Transaction;

        rand bit [31:0] addr;
        rand bit [31:0] data;
    constraint addr_c{
        addr <=32'h4000_8FFF &&
        addr >=  32'h4000_8000 ;
    }
        function void display();
            $display("Addr = %0h", addr);
            $display("Data = %0h", data);
        endfunction

endclass

module tb;
initial begin
Transaction tr[100000];

foreach (tr[i]) begin
    tr[i] = new();
    tr[i].randomize();
    $display ("-----------------");
    tr[i].display;
end
end

endmodule
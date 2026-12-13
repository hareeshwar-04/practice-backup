

class transaction;
 int addr;
 int data;

 function transaction copy();

    transaction temp;
    temp = new();
    temp.addr = this.addr;
    temp.data = this.data;

    return temp;
 endfunction
    
endclass

module tb;

transaction a , b , c , d , e;
mailbox #(transaction) mbx;
initial begin
   a = new();
   a.addr = 5;
   a.data = 10;
   b = a.copy(); //temp , a object 
   c = a.copy();
   c.addr = 50;
   b.addr = 40;

   mbx = new(2);
   mbx.put(a);
   mbx.put(b);
   

   mbx.get(d); //first a got pushed , so a will be fectched
   mbx.get(e);
   mbx.get(c);
    $display (" %0d %0d  " , d.addr , e.addr ); //output = 5 5 50
end

endmodule




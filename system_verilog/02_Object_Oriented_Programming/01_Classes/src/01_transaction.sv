class AxiTransaction;
    rand bit [31:0] address;
    rand bit [31:0] data;
    int id;


    function new (int id);

        this.id = id;

    endfunction


    function void display();

        $display ("%0d --- 0x%08h ---- 0x%08h" , id , address , data);
    
    endfunction


    function bit compare(AxiTransaction other);

        return ((this.id ==other.id) && (this.address== other.address) && (this.data == other.data));
    
    endfunction               


    function AxiTransaction copy();

        AxiTransaction temp;
        temp=new(this.id);  
        temp.address= this.address;
        temp.data = this.data;

        return temp;
    endfunction
endclass
module tb;

    AxiTransaction tx1, tx2;

    initial begin

        tx1 = new(1);

        
        assert(tx1.randomize());

        $display("\nOriginal Transaction");
        tx1.display();

        
        tx2 = tx1.copy();

        $display("\nCopied Transaction");
        tx2.display();

       
        if (tx1.compare(tx2))
            $display("Transactions are IDENTICAL");
        else
            $display("Transactions are DIFFERENT");

        
        tx2.data = 32'hDEADBEEF;

        $display("\nAfter modifying copied transaction");

        tx1.display();
        tx2.display();

        if (tx1.compare(tx2))
            $display("Transactions are IDENTICAL");
        else
            $display("Transactions are DIFFERENT");

    end

endmodule

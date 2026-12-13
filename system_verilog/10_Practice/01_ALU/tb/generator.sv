`include "tb_pkg.sv"

class generator ;

    mailbox #(transaction) gen2drv;
    int count;
    event drv_done;
    function new (mailbox #(transaction) gen2drv , int count , event drv_done);
        this.gen2drv = gen2drv;
        this.count = count;
        this.drv_done = drv_done;
    endfunction

    task run ();

        transaction tr;
        
        for (int i =0 ; i < count ; i ++) begin
            tr = new();
            tr.ID ++;
            
            if (tr.randomize()) begin
                
                tr.display("GENERATOR");
                gen2drv.put(tr);
            end
            else begin
                $display("Generation failed");
            end
            @(drv_done);
        end
        $display("-------------------");
        $display("Generator finished");
        $display("-------------------");
    endtask

endclass
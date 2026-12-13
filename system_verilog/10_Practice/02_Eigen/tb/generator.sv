`include "tb_pkg.sv"
import tb_pkg::*;
class generator;

    mailbox #(transaction) gen2drv;
    int count;
    event drv_done;
    int tr_no = 0;
    function new(mailbox #(transaction) gen2drv, int count);
        this.gen2drv = gen2drv;
        this.count   = count;
    endfunction

    task run();
        transaction tr;
        tr= new();
        tr.reset = 1;
        tr.in_valid = 0;
        tr.display("GENERATOR");
        gen2drv.put(tr);
        
        for (int i = 0; i < count; i++) begin
            tr = new();
            
            tr.reset = 0;
            tr.in_valid = 1 ;
            if (tr.randomize()) begin
                tr.ID = tr_no ;
               //tr.display("GENERATOR");
                gen2drv.put(tr);
                tr_no ++;
            end else begin
                $display("Generation failed");
            end
        end
        $display("-------------------");
        $display("Generator finished");
        $display("-------------------");
    endtask

endclass
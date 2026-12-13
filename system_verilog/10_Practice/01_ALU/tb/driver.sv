`include "tb_pkg.sv"

class driver;

 virtual alu_if vif;
 mailbox #(transaction) gen2drv , drv2scb;
 event drv_done;

    function new(virtual alu_if vif , mailbox #(transaction) gen2drv , mailbox #(transaction) drv2scb , event drv_done);
        this.vif = vif;
        this.gen2drv = gen2drv;
        this.drv2scb = drv2scb;
       this.drv_done = drv_done;
    endfunction
 
    task run();
        transaction tr;
        repeat(100) begin
            
            gen2drv.get(tr);
            @(posedge vif.clk) ;
                if (tr.rst) begin
                    vif.rst <= tr.rst;
                   ->drv_done; 
                end 
                else begin
                vif.rst <= tr.rst;
                vif.a <= tr.a;
                vif.b <= tr.b;
                vif.opcode <= tr.opcode;
                 drv2scb.put(tr);
                ->drv_done;
                tr.display("DRIVER");
                end  
        end
        $display("-------------------");
        $display("Driver finished");
        $display("-------------------");
    endtask

endclass
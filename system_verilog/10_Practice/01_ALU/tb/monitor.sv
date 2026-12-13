`include "tb_pkg.sv"

class monitor;

    mailbox #(transaction) mon2scb ;
    virtual alu_if vif;

    function new(virtual alu_if vif ,mailbox #(transaction) mon2scb );
        this.mon2scb = mon2scb;
        this.vif = vif;
    endfunction

    task run();
        transaction tr;
        @(posedge vif.clk);
        forever begin
            
            @(posedge vif.clk);
            #1;
            if (vif.valid) begin
                tr = new();
                tr.result = vif.result;
                tr.carry  = vif.carry;
                tr.zero   = vif.zero;
                tr.valid  = vif.valid;
                mon2scb.put(tr); //outputs mailbox
            end
            
        end
        $display("-------------------");
        $display("Monitor finished");
        $display("-------------------");
    endtask

endclass
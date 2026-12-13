`include "tb_pkg.sv"
import tb_pkg::*;
class monitor;

    virtual eigen_if vif;
    mailbox #(transaction) mon2scb;
    int count;
    int tr_no = -1;
    function new(virtual eigen_if vif, mailbox #(transaction) mon2scb, int count);
        this.vif     = vif;
        this.mon2scb = mon2scb;
        this.count   = count;
    endfunction

    task run();
        transaction tr;
        repeat(count) begin
            @(posedge vif.clk);
            #1;
            
                tr = new();
                tr.reset = vif.reset;
                tr.in_valid = vif.in_valid;
                tr.centred_pixels = vif.centred_pixels;
                tr.weights = vif.weights;
                tr.acc       = vif.acc;
                tr.out_valid = vif.out_valid;
                tr.ID = tr_no;
                mon2scb.put(tr);
                tr_no ++;
            /*$display("[MON][ID=%0d] reset=%0d in_valid=%0d acc[0]=%0d acc[1]=%0d out_valid=%0d \n",
         tr.ID, tr.reset, tr.in_valid,
         tr.acc[0], tr.acc[1], tr.out_valid); */
        end
        $display("-------------------");
        $display("Monitor finished");
        $display("-------------------");
        
    endtask

endclass
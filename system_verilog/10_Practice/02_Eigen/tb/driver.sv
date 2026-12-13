`include "tb_pkg.sv"
import tb_pkg::*;
class driver;

    virtual eigen_if vif;
    mailbox #(transaction) gen2drv;
    int count;
    int tr_no = 0;
    event driver_done;
    function new(virtual eigen_if vif, mailbox #(transaction) gen2drv, int count , event driver_done);
        this.vif     = vif;
        this.gen2drv = gen2drv;
        this.driver_done = driver_done;
        this.count   = count;
    endfunction
 
    task run();
        transaction tr;
        repeat(count) begin
            gen2drv.get(tr);
            
            @(negedge vif.clk);
            vif.reset          <= tr.reset;
            vif.in_valid       <= tr.in_valid;
            vif.centred_pixels <= tr.centred_pixels;
            vif.weights        <= tr.weights;
            tr.ID = tr_no;
            tr.display("DRIVER");
            tr_no ++;
        end  
        $display("-------------------");
        $display("Driver finished");
        $display("-------------------");
        ->driver_done;
    endtask

endclass


`include "tb_pkg.sv"
import tb_pkg::*;
class environment;

    int count;
    generator  gen;
    driver     drv;
    monitor    mon;
    scoreboard scb;

    virtual eigen_if vif;

    mailbox #(transaction) gen2drv;
    
    mailbox #(transaction) mon2scb;
    event driver_done;
    function new(virtual eigen_if vif, int count);
        this.vif   = vif;
        this.count = count;
    endfunction

    task run();
        gen2drv = new();
        
        mon2scb = new();

        gen = new(gen2drv, count);
        drv = new(vif, gen2drv, count , driver_done);
        mon = new(vif, mon2scb, count);
        scb = new( mon2scb);


        fork 
              gen.run();
              drv.run();
              mon.run();
              scb.run();
                
        join_none
        @driver_done;
                    disable fork;
                    #100;
        $finish;
    endtask

endclass
`include "tb_pkg.sv"

class environment;

int count;
generator gen;
driver drv;
monitor mon;
scoreboard scb;

virtual alu_if vif;

mailbox #(transaction) gen2drv;
mailbox #(transaction) drv2scb;
mailbox #(transaction) mon2scb;
event drv_done;
function new(virtual alu_if vif , int count);

    this.vif = vif;
    this.count = count;

endfunction

task run();
    gen2drv = new();
    drv2scb = new();
    mon2scb = new();

    gen = new(gen2drv , count , drv_done);
    drv = new(vif , gen2drv , drv2scb ,drv_done);
    mon = new(vif , mon2scb);
    scb = new(drv2scb , mon2scb);
    vif.rst = 0;
    fork 
        gen.run();
        drv.run();
        mon.run();
        scb.run();
join_any     
    #100;
    $finish;
endtask

endclass
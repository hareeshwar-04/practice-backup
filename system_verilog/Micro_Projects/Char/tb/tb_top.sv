`timescale 1ns/1ps

interface mm_if;

    logic        clk;
    logic        rst;
    logic [7:0]  a00, a01, a10, a11;
    logic [7:0]  b00, b01, b10, b11;
    logic [15:0] c00, c01, c10, c11;

endinterface


class mm_transaction;

    rand bit [7:0] a00, a01, a10, a11;
    rand bit [7:0] b00, b01, b10, b11;

    logic [15:0] c00, c01, c10, c11;

    constraint valid_range_c
    {
        a00 inside {[0:180]};
        a01 inside {[0:180]};
        a10 inside {[0:180]};
        a11 inside {[0:180]};
        b00 inside {[0:180]};
        b01 inside {[0:180]};
        b10 inside {[0:180]};
        b11 inside {[0:180]};
    }

endclass


class mm_generator;

    mailbox #(mm_transaction) gen2drv;
    int n;

    function new
    (
        mailbox #(mm_transaction) gen2drv,
        int n
    );

        this.gen2drv = gen2drv;
        this.n       = n;

    endfunction


    task run();

        mm_transaction tr;

        repeat(n)
        begin

            tr = new();

            if(!tr.randomize())
                $fatal(1, "Randomization failed");

            gen2drv.put(tr);

        end

    endtask

endclass


class mm_driver;

    virtual mm_if vif;

    mailbox #(mm_transaction) gen2drv;

    int n;

    function new
    (
        virtual mm_if vif,
        mailbox #(mm_transaction) gen2drv,
        int n
    );

        this.vif     = vif;
        this.gen2drv = gen2drv;
        this.n       = n;

    endfunction


    task run();

        mm_transaction tr;

        repeat(n)
        begin

            gen2drv.get(tr);

            @(negedge vif.clk);

            vif.a00 = tr.a00;
            vif.a01 = tr.a01;
            vif.a10 = tr.a10;
            vif.a11 = tr.a11;

            vif.b00 = tr.b00;
            vif.b01 = tr.b01;
            vif.b10 = tr.b10;
            vif.b11 = tr.b11;

        end

    endtask

endclass


class mm_monitor;

    virtual mm_if vif;

    mailbox #(mm_transaction) mon2sb;

    int n;

    function new
    (
        virtual mm_if vif,
        mailbox #(mm_transaction) mon2sb,
        int n
    );

        this.vif    = vif;
        this.mon2sb = mon2sb;
        this.n      = n;

    endfunction


    task run();

        mm_transaction tr;

        repeat(n)
        begin

            @(posedge vif.clk);

            #1;

            tr = new();

            tr.a00 = vif.a00;
            tr.a01 = vif.a01;
            tr.a10 = vif.a10;
            tr.a11 = vif.a11;

            tr.b00 = vif.b00;
            tr.b01 = vif.b01;
            tr.b10 = vif.b10;
            tr.b11 = vif.b11;

            tr.c00 = vif.c00;
            tr.c01 = vif.c01;
            tr.c10 = vif.c10;
            tr.c11 = vif.c11;

            mon2sb.put(tr);

        end

    endtask

endclass


class mm_scoreboard;

    mailbox #(mm_transaction) mon2sb;

    int n;
    int pass = 0;
    int fail = 0;


    function new
    (
        mailbox #(mm_transaction) mon2sb,
        int n
    );

        this.mon2sb = mon2sb;
        this.n      = n;

    endfunction


    task run();

        mm_transaction tr;

        logic [15:0] exp_c00, exp_c01, exp_c10, exp_c11;
        int tc_id = 0;

        repeat(n)
        begin

            mon2sb.get(tr);
            tc_id++;

            exp_c00 = (tr.a00 * tr.b00) + (tr.a01 * tr.b10);
            exp_c01 = (tr.a00 * tr.b01) + (tr.a01 * tr.b11);
            exp_c10 = (tr.a10 * tr.b00) + (tr.a11 * tr.b10);
            exp_c11 = (tr.a10 * tr.b01) + (tr.a11 * tr.b11);

            if((tr.c00 === exp_c00) &&
               (tr.c01 === exp_c01) &&
               (tr.c10 === exp_c10) &&
               (tr.c11 === exp_c11))
            begin

                pass++;

                if(tc_id <= 10)
                begin
                    $display(
                        "[TC #%02d PASS] A=[[%3d,%3d],[%3d,%3d]] B=[[%3d,%3d],[%3d,%3d]] | Exp C=[[%5d,%5d],[%5d,%5d]] | Act C=[[%5d,%5d],[%5d,%5d]]",
                        tc_id,
                        tr.a00, tr.a01, tr.a10, tr.a11,
                        tr.b00, tr.b01, tr.b10, tr.b11,
                        exp_c00, exp_c01, exp_c10, exp_c11,
                        tr.c00, tr.c01, tr.c10, tr.c11
                    );
                end

            end

            else
            begin

                fail++;

                $display(
                    "ERROR [TC #%02d]: A=[[%0d,%0d],[%0d,%0d]] B=[[%0d,%0d],[%0d,%0d]] Expected=[[%0d,%0d],[%0d,%0d]] Actual=[[%0d,%0d],[%0d,%0d]]",
                    tc_id,
                    tr.a00, tr.a01, tr.a10, tr.a11,
                    tr.b00, tr.b01, tr.b10, tr.b11,
                    exp_c00, exp_c01, exp_c10, exp_c11,
                    tr.c00, tr.c01, tr.c10, tr.c11
                );

            end

        end

    endtask

endclass


class mm_environment;

    virtual mm_if vif;

    mailbox #(mm_transaction) gen2drv;
    mailbox #(mm_transaction) mon2sb;

    mm_generator  gen;
    mm_driver     drv;
    mm_monitor    mon;
    mm_scoreboard sb;

    int n;


    function new
    (
        virtual mm_if vif,
        int n
    );

        this.vif = vif;
        this.n   = n;

        gen2drv = new();
        mon2sb  = new();

        gen = new(
            gen2drv,
            n
        );

        drv = new(
            vif,
            gen2drv,
            n
        );

        mon = new(
            vif,
            mon2sb,
            n
        );

        sb = new(
            mon2sb,
            n
        );

    endfunction


    task run();

        fork

            gen.run();
            drv.run();
            mon.run();
            sb.run();

        join

    endtask


    function void report();

        $display("");
        $display("==============================");
        $display("FINAL VERIFICATION REPORT");
        $display("TOTAL    = %0d", n);
        $display("PASS     = %0d", sb.pass);
        $display("FAIL     = %0d", sb.fail);
        $display("==============================");

    endfunction

endclass


module tb_top;

    parameter int N = 100;

    mm_if intf();


    matrix_multiplier_8bit dut
    (
        .clk (intf.clk),
        .rst (intf.rst),
        .a00 (intf.a00),
        .a01 (intf.a01),
        .a10 (intf.a10),
        .a11 (intf.a11),
        .b00 (intf.b00),
        .b01 (intf.b01),
        .b10 (intf.b10),
        .b11 (intf.b11),
        .c00 (intf.c00),
        .c01 (intf.c01),
        .c10 (intf.c10),
        .c11 (intf.c11)
    );


    mm_environment env;


    initial
    begin

        intf.clk = 0;

        forever #5
            intf.clk = ~intf.clk;

    end


    initial
    begin

        $dumpfile("waveform.vcd");
        $dumpvars(0, tb_top);

        intf.rst = 1;
        intf.a00 = 0; intf.a01 = 0; intf.a10 = 0; intf.a11 = 0;
        intf.b00 = 0; intf.b01 = 0; intf.b10 = 0; intf.b11 = 0;

        repeat(2)
            @(posedge intf.clk);

        #1;

        intf.rst = 0;

        env = new(
            intf,
            N
        );

        env.run();

        env.report();

        #10;
        $finish;

    end

endmodule

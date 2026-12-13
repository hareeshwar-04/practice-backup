`timescale 1ns/1ps

interface fir_if;

    logic        clk;
    logic        rst;
    logic        i_valid;
    logic        i_ready;
    logic signed [15:0] i_data;
    logic        o_valid;
    logic        o_ready;
    logic signed [34:0] o_data;

endinterface


class fir_transaction;

    rand bit signed [15:0] i_data;
    logic signed [34:0]    o_data;

    constraint valid_range_c
    {
        i_data inside {[-25000:25000]};
    }

endclass


class fir_generator;

    mailbox #(fir_transaction) gen2drv;
    int n;

    function new
    (
        mailbox #(fir_transaction) gen2drv,
        int n
    );
        this.gen2drv = gen2drv;
        this.n       = n;
    endfunction

    task run();
        fir_transaction tr;
        repeat(n)
        begin
            tr = new();
            if(!tr.randomize())
                $fatal(1, "Randomization failed");
            gen2drv.put(tr);
        end
    endtask

endclass


class fir_driver;

    virtual fir_if vif;
    mailbox #(fir_transaction) gen2drv;
    int n;

    function new
    (
        virtual fir_if vif,
        mailbox #(fir_transaction) gen2drv,
        int n
    );
        this.vif     = vif;
        this.gen2drv = gen2drv;
        this.n       = n;
    endfunction

    task run();
        fir_transaction tr;
        repeat(n)
        begin
            gen2drv.get(tr);
            @(negedge vif.clk);
            while(!vif.i_ready)
                @(negedge vif.clk);
            vif.i_valid <= 1'b1;
            vif.i_data  <= tr.i_data;
        end
        @(negedge vif.clk);
        vif.i_valid <= 1'b0;
        vif.i_data  <= 16'sd0;
    endtask

endclass


class fir_monitor;

    virtual fir_if vif;
    mailbox #(fir_transaction) mon2sb;
    int n;

    function new
    (
        virtual fir_if vif,
        mailbox #(fir_transaction) mon2sb,
        int n
    );
        this.vif    = vif;
        this.mon2sb = mon2sb;
        this.n      = n;
    endfunction

    task run();
        fir_transaction tr;
        int count = 0;
        while(count < n)
        begin
            @(posedge vif.clk);
            #1;
            if(vif.o_valid)
            begin
                tr = new();
                tr.o_data = vif.o_data;
                mon2sb.put(tr);
                count++;
            end
        end
    endtask

endclass


class fir_scoreboard;

    virtual fir_if vif;
    mailbox #(fir_transaction) mon2sb;
    int n;
    int pass = 0;
    int fail = 0;

    localparam logic signed [15:0] H [0:7] = '{
        -16'sd85, -16'sd375, 16'sd1585, 16'sd7066,
         16'sd7066, 16'sd1585, -16'sd375, -16'sd85
    };

    logic signed [15:0] delay_line [0:7];
    logic signed [34:0] expected_q [$];
    logic signed [15:0] input_history [$];

    function new
    (
        virtual fir_if vif,
        mailbox #(fir_transaction) mon2sb,
        int n
    );
        this.vif    = vif;
        this.mon2sb = mon2sb;
        this.n      = n;
        for(int i = 0; i < 8; i++)
            delay_line[i] = 16'sd0;
    endfunction

    task calculate_golden();
        logic signed [34:0] sum;
        forever
        begin
            @(posedge vif.clk);
            #1;
            if(!vif.rst && vif.i_valid && vif.i_ready)
            begin
                input_history.push_back(vif.i_data);
                for(int i = 7; i > 0; i--)
                    delay_line[i] = delay_line[i-1];
                delay_line[0] = vif.i_data;

                sum = '0;
                for(int i = 0; i < 8; i++)
                    sum = sum + (delay_line[i] * H[i]);
                expected_q.push_back(sum);
            end
        end
    endtask

    task check_outputs();
        fir_transaction tr;
        logic signed [34:0] exp_val;
        logic signed [15:0] in_val;
        int tc_id = 0;

        repeat(n)
        begin
            mon2sb.get(tr);
            tc_id++;

            while(expected_q.size() == 0)
                #1;

            exp_val = expected_q.pop_front();
            in_val  = input_history.pop_front();

            if(tr.o_data === exp_val)
            begin
                pass++;
                if(tc_id <= 10)
                begin
                    $display(
                        "[TC #%02d PASS] In = %6d | Exp = %11d | Act = %11d",
                        tc_id, in_val, exp_val, tr.o_data
                    );
                end
            end
            else
            begin
                fail++;
                $display(
                    "ERROR [TC #%02d]: In = %6d | Exp = %11d | Act = %11d",
                    tc_id, in_val, exp_val, tr.o_data
                );
            end
        end
    endtask

    task run();
        fork
            calculate_golden();
            check_outputs();
        join_any
    endtask

endclass


class fir_environment;

    virtual fir_if vif;
    mailbox #(fir_transaction) gen2drv;
    mailbox #(fir_transaction) mon2sb;

    fir_generator  gen;
    fir_driver     drv;
    fir_monitor    mon;
    fir_scoreboard sb;
    int n;

    function new
    (
        virtual fir_if vif,
        int n
    );
        this.vif = vif;
        this.n   = n;

        gen2drv = new();
        mon2sb  = new();

        gen = new(gen2drv, n);
        drv = new(vif, gen2drv, n);
        mon = new(vif, mon2sb, n);
        sb  = new(vif, mon2sb, n);
    endfunction

    task run();
        fork
            gen.run();
            drv.run();
            mon.run();
            sb.run();
        join_any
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

    fir_if intf();

    fir_filter dut
    (
        .clk     (intf.clk),
        .rst     (intf.rst),
        .i_valid (intf.i_valid),
        .i_ready (intf.i_ready),
        .i_data  (intf.i_data),
        .o_valid (intf.o_valid),
        .o_ready (intf.o_ready),
        .o_data  (intf.o_data)
    );

    fir_environment env;

    initial
    begin
        intf.clk = 0;
        forever #5 intf.clk = ~intf.clk;
    end

    initial
    begin
        $dumpfile("waveform.vcd");
        $dumpvars(0, tb_top);

        intf.rst     = 1;
        intf.i_valid = 0;
        intf.i_data  = 0;
        intf.o_ready = 1;

        repeat(2)
            @(posedge intf.clk);
        #1;
        intf.rst = 0;

        env = new(intf, N);
        env.run();

        // Wait for all N samples to be monitored and checked
        wait(env.sb.pass + env.sb.fail == N);
        #20;

        env.report();

        #10;
        $finish;
    end

endmodule

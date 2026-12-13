`timescale 1ns/1ps

interface tea_if;

    logic         clk;
    logic         rst;
    logic         start;
    logic [63:0]  plaintext;
    logic [127:0] key;
    logic         ready;
    logic [63:0]  ciphertext;
    logic         busy;

endinterface


class tea_transaction;

    rand bit [63:0]  plaintext;
    rand bit [127:0] key;
    logic [63:0]     ciphertext;

endclass


class tea_generator;

    mailbox #(tea_transaction) gen2drv;
    int n;

    function new
    (
        mailbox #(tea_transaction) gen2drv,
        int n
    );
        this.gen2drv = gen2drv;
        this.n       = n;
    endfunction

    task run();
        tea_transaction tr;
        repeat(n)
        begin
            tr = new();
            if(!tr.randomize())
                $fatal(1, "Randomization failed");
            gen2drv.put(tr);
        end
    endtask

endclass


class tea_driver;

    virtual tea_if vif;
    mailbox #(tea_transaction) gen2drv;
    int n;

    function new
    (
        virtual tea_if vif,
        mailbox #(tea_transaction) gen2drv,
        int n
    );
        this.vif     = vif;
        this.gen2drv = gen2drv;
        this.n       = n;
    endfunction

    task run();
        tea_transaction tr;
        repeat(n)
        begin
            gen2drv.get(tr);

            // Wait until DUT is completely idle
            @(negedge vif.clk);
            while(vif.busy || vif.ready)
                @(negedge vif.clk);

            vif.plaintext <= tr.plaintext;
            vif.key       <= tr.key;
            vif.start     <= 1'b1;

            @(negedge vif.clk);
            vif.start     <= 1'b0;

            // Wait for ready pulse
            @(posedge vif.ready);
            @(negedge vif.clk);
        end
    endtask

endclass


class tea_monitor;

    virtual tea_if vif;
    mailbox #(tea_transaction) mon2sb;
    int n;

    logic [63:0]  pt_queue [$];
    logic [127:0] key_queue [$];

    function new
    (
        virtual tea_if vif,
        mailbox #(tea_transaction) mon2sb,
        int n
    );
        this.vif    = vif;
        this.mon2sb = mon2sb;
        this.n      = n;
    endfunction

    task capture_inputs();
        forever
        begin
            @(posedge vif.clk);
            #1;
            if(!vif.rst && vif.start)
            begin
                pt_queue.push_back(vif.plaintext);
                key_queue.push_back(vif.key);
            end
        end
    endtask

    task capture_outputs();
        tea_transaction tr;
        int count = 0;
        while(count < n)
        begin
            @(posedge vif.clk);
            #1;
            if(vif.ready)
            begin
                tr = new();
                tr.plaintext  = pt_queue.pop_front();
                tr.key        = key_queue.pop_front();
                tr.ciphertext = vif.ciphertext;
                mon2sb.put(tr);
                count++;
            end
        end
    endtask

    task run();
        fork
            capture_inputs();
            capture_outputs();
        join_any
    endtask

endclass


class tea_scoreboard;

    mailbox #(tea_transaction) mon2sb;
    int n;
    int pass = 0;
    int fail = 0;

    localparam logic [31:0] DELTA = 32'h9E3779B9;

    function new
    (
        mailbox #(tea_transaction) mon2sb,
        int n
    );
        this.mon2sb = mon2sb;
        this.n      = n;
    endfunction

    // Golden TEA Software Reference Model
    function bit [63:0] tea_ref_encrypt(bit [63:0] pt, bit [127:0] k);
        bit [31:0] v0, v1;
        bit [31:0] k0, k1, k2, k3;
        bit [31:0] sum;

        v0 = pt[63:32];
        v1 = pt[31:0];
        k0 = k[127:96];
        k1 = k[95:64];
        k2 = k[63:32];
        k3 = k[31:0];
        sum = 32'd0;

        for (int i = 0; i < 32; i++)
        begin
            sum = sum + DELTA;
            v0  = v0 + (((v1 << 4) + k0) ^ (v1 + sum) ^ ((v1 >> 5) + k1));
            v1  = v1 + (((v0 << 4) + k2) ^ (v0 + sum) ^ ((v0 >> 5) + k3));
        end

        return {v0, v1};
    endfunction

    task run();
        tea_transaction tr;
        bit [63:0] exp_cipher;
        int tc_id = 0;

        repeat(n)
        begin
            mon2sb.get(tr);
            tc_id++;

            exp_cipher = tea_ref_encrypt(tr.plaintext, tr.key);

            if(tr.ciphertext === exp_cipher)
            begin
                pass++;
                if(tc_id <= 10)
                begin
                    $display(
                        "[TC #%02d PASS] Plain = 0x%016h | Exp = 0x%016h | Act = 0x%016h",
                        tc_id, tr.plaintext, exp_cipher, tr.ciphertext
                    );
                end
            end
            else
            begin
                fail++;
                $display(
                    "ERROR [TC #%02d]: Plain = 0x%016h | Key = 0x%032h | Exp = 0x%016h | Act = 0x%016h",
                    tc_id, tr.plaintext, tr.key, exp_cipher, tr.ciphertext
                );
            end
        end
    endtask

endclass


class tea_environment;

    virtual tea_if vif;
    mailbox #(tea_transaction) gen2drv;
    mailbox #(tea_transaction) mon2sb;

    tea_generator  gen;
    tea_driver     drv;
    tea_monitor    mon;
    tea_scoreboard sb;
    int n;

    function new
    (
        virtual tea_if vif,
        int n
    );
        this.vif = vif;
        this.n   = n;

        gen2drv = new();
        mon2sb  = new();

        gen = new(gen2drv, n);
        drv = new(vif, gen2drv, n);
        mon = new(vif, mon2sb, n);
        sb  = new(mon2sb, n);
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

    tea_if intf();

    tea_encryption_core dut
    (
        .clk        (intf.clk),
        .rst        (intf.rst),
        .start      (intf.start),
        .plaintext  (intf.plaintext),
        .key        (intf.key),
        .ready      (intf.ready),
        .ciphertext (intf.ciphertext),
        .busy       (intf.busy)
    );

    tea_environment env;

    initial
    begin
        intf.clk = 0;
        forever #5 intf.clk = ~intf.clk;
    end

    initial
    begin
        $dumpfile("waveform.vcd");
        $dumpvars(0, tb_top);

        intf.rst       = 1;
        intf.start     = 0;
        intf.plaintext = 64'd0;
        intf.key       = 128'd0;

        repeat(2)
            @(posedge intf.clk);
        #1;
        intf.rst = 0;

        env = new(intf, N);
        env.run();

        // Wait for all N encryptions to complete and verify
        wait(env.sb.pass + env.sb.fail == N);
        #20;

        env.report();

        #10;
        $finish;
    end

endmodule

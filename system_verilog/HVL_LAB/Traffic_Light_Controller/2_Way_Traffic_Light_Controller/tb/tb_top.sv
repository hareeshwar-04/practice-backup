`timescale 1ns/1ps

interface tlc_if;

    logic       clk;
    logic       rst;
    logic [2:0] ns_light;
    logic [2:0] ew_light;

endinterface


class tlc_transaction;

    rand bit rst;

    logic [2:0] ns_light;
    logic [2:0] ew_light;

    constraint rst_c
    {
        rst dist {0 := 97, 1 := 3};
    }

endclass


class tlc_generator;

    mailbox #(tlc_transaction) gen2drv;
    int n;

    function new
    (
        mailbox #(tlc_transaction) gen2drv,
        int n
    );

        this.gen2drv = gen2drv;
        this.n       = n;

    endfunction


    task run();

        tlc_transaction tr;

        repeat(n)
        begin

            tr = new();

            if(!tr.randomize())
                $display("Randomization failed");

            gen2drv.put(tr);

        end

    endtask

endclass


class tlc_driver;

    virtual tlc_if vif;

    mailbox #(tlc_transaction) gen2drv;

    int n;

    function new
    (
        virtual tlc_if vif,
        mailbox #(tlc_transaction) gen2drv,
        int n
    );

        this.vif     = vif;
        this.gen2drv = gen2drv;
        this.n       = n;

    endfunction


    task run();

        tlc_transaction tr;

        repeat(n)
        begin

            gen2drv.get(tr);

            @(negedge vif.clk);

            vif.rst = tr.rst;

        end

    endtask

endclass


class tlc_monitor;

    virtual tlc_if vif;

    mailbox #(tlc_transaction) mon2sb;
    int n;

    function new
    (
        virtual tlc_if vif,
        mailbox #(tlc_transaction) mon2sb,
        int n
    );

        this.vif    = vif;
        this.mon2sb = mon2sb;
        this.n      = n;

    endfunction


    task run();

        tlc_transaction tr;

        repeat(n)
        begin

            @(posedge vif.clk);

            tr = new();
            tr.rst = vif.rst;

            #1;

            tr.ns_light = vif.ns_light;
            tr.ew_light = vif.ew_light;
            mon2sb.put(tr);

        end

    endtask

endclass


class tlc_scoreboard;

    mailbox #(tlc_transaction) mon2sb;

    logic [1:0] exp_state = 2'b00;
    logic [3:0] exp_count = 4'd0;

    int n;
    int pass = 0;
    int fail = 0;


    function new
    (
        mailbox #(tlc_transaction) mon2sb,
        int n
    );

        this.mon2sb = mon2sb;
        this.n      = n;

    endfunction


    task run();

        tlc_transaction tr;
        logic [2:0] exp_ns, exp_ew;

        repeat(n)
        begin

            mon2sb.get(tr);

            if(tr.rst)
            begin
                exp_state = 2'b00;
                exp_count = 4'd0;
            end
            else
            begin
                case(exp_state)
                    2'b00: begin // NS GREEN (10 cycles), EW RED
                        if(exp_count == 4'd9) begin
                            exp_state = 2'b01;
                            exp_count = 4'd0;
                        end
                        else begin
                            exp_count = exp_count + 4'd1;
                        end
                    end
                    2'b01: begin // NS YELLOW (3 cycles), EW RED
                        if(exp_count == 4'd2) begin
                            exp_state = 2'b10;
                            exp_count = 4'd0;
                        end
                        else begin
                            exp_count = exp_count + 4'd1;
                        end
                    end
                    2'b10: begin // NS RED, EW GREEN (10 cycles)
                        if(exp_count == 4'd9) begin
                            exp_state = 2'b11;
                            exp_count = 4'd0;
                        end
                        else begin
                            exp_count = exp_count + 4'd1;
                        end
                    end
                    2'b11: begin // NS RED, EW YELLOW (3 cycles)
                        if(exp_count == 4'd2) begin
                            exp_state = 2'b00;
                            exp_count = 4'd0;
                        end
                        else begin
                            exp_count = exp_count + 4'd1;
                        end
                    end
                    default: begin
                        exp_state = 2'b00;
                        exp_count = 4'd0;
                    end
                endcase
            end

            case(exp_state)
                2'b00: begin exp_ns = 3'b001; exp_ew = 3'b100; end
                2'b01: begin exp_ns = 3'b010; exp_ew = 3'b100; end
                2'b10: begin exp_ns = 3'b100; exp_ew = 3'b001; end
                2'b11: begin exp_ns = 3'b100; exp_ew = 3'b010; end
            endcase

            if((tr.ns_light === exp_ns) && (tr.ew_light === exp_ew))
            begin

                pass++;

            end

            else
            begin

                fail++;

                $display(
                    "ERROR: RST=%b Exp_NS=%b,EW=%b Act_NS=%b,EW=%b",
                    tr.rst,
                    exp_ns,
                    exp_ew,
                    tr.ns_light,
                    tr.ew_light
                );

            end

        end

        $display("PASS = %0d | FAIL = %0d", pass, fail);

    endtask

endclass


class tlc_environment;

    virtual tlc_if vif;

    mailbox #(tlc_transaction) gen2drv;
    mailbox #(tlc_transaction) mon2sb;

    tlc_generator  gen;
    tlc_driver     drv;
    tlc_monitor    mon;
    tlc_scoreboard sb;
    int n;


    function new
    (
        virtual tlc_if vif,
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

endclass


module tb_top;

    parameter int N = 100;

    tlc_if intf();


    traffic_light_controller dut
    (
        .clk      (intf.clk),
        .rst      (intf.rst),
        .ns_light (intf.ns_light),
        .ew_light (intf.ew_light)
    );


    tlc_environment env;


    initial
    begin

        intf.clk = 0;

        forever #5
            intf.clk = ~intf.clk;

    end


    initial
    begin

        intf.rst = 1;

        repeat(2)
            @(posedge intf.clk);

        #1;

        intf.rst = 0;

        env = new(
            intf,
            N
        );

        env.run();

        $finish;

    end

endmodule

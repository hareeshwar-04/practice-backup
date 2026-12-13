`timescale 1ns/1ps

interface router_if;

    logic       clk;
    logic       rst;
    logic       pkt_valid;
    logic       pkt_corrupt;
    logic       pkt_prio;
    logic [9:0] pkt_in;

    logic [7:0] port0_out;
    logic [7:0] port1_out;
    logic [7:0] port2_out;
    logic [7:0] port3_out;
    logic [3:0] valid_out;
    logic       prio_active;
    logic       drop_err;

endinterface


class Packet;

    rand bit [1:0] dest_addr;
    rand bit [7:0] payload;

    bit       pkt_valid;
    bit       pkt_corrupt;
    bit       pkt_prio;

    logic [7:0] port0_out;
    logic [7:0] port1_out;
    logic [7:0] port2_out;
    logic [7:0] port3_out;
    logic [3:0] valid_out;
    logic       prio_active;
    logic       drop_err;

    constraint port_congestion_c
    {
        dest_addr dist {
            2'b00 := 60,
            2'b01 := 15,
            2'b10 := 15,
            2'b11 := 10
        };
        payload inside {[8'h11 : 8'hFE]};
    }

    function new();
        this.pkt_valid   = 1'b1;
        this.pkt_corrupt = 1'b0;
        this.pkt_prio    = 1'b0;
    endfunction

    virtual function string get_type();
        return "NORMAL  ";
    endfunction

endclass


class PriorityPacket extends Packet;

    function new();
        super.new();
        this.pkt_prio    = 1'b1;
        this.pkt_corrupt = 1'b0;
    endfunction

    virtual function string get_type();
        return "PRIORITY";
    endfunction

endclass


class BadPacket extends Packet;

    function new();
        super.new();
        this.pkt_corrupt = 1'b1;
        this.pkt_prio    = 1'b0;
    endfunction

    virtual function string get_type();
        return "BAD_PKT ";
    endfunction

endclass


class router_generator;

    mailbox #(Packet) gen2drv;
    int n;

    function new
    (
        mailbox #(Packet) gen2drv,
        int n
    );
        this.gen2drv = gen2drv;
        this.n       = n;
    endfunction

    task run();

        Packet         base_pkt;
        PriorityPacket prio_pkt;
        BadPacket      bad_pkt;
        int            sel;

        repeat(n)
        begin
            sel = $urandom_range(0, 99);

            if (sel < 65) begin
                base_pkt = new();
                if (!base_pkt.randomize())
                    $display("Randomization failed for base_pkt");
                gen2drv.put(base_pkt);
            end
            else if (sel < 88) begin
                prio_pkt = new();
                if (!prio_pkt.randomize())
                    $display("Randomization failed for prio_pkt");
                gen2drv.put(prio_pkt);
            end
            else begin
                bad_pkt = new();
                if (!bad_pkt.randomize())
                    $display("Randomization failed for bad_pkt");
                gen2drv.put(bad_pkt);
            end
        end

    endtask

endclass


class router_driver;

    virtual router_if vif;
    mailbox #(Packet) gen2drv;
    int n;

    function new
    (
        virtual router_if vif,
        mailbox #(Packet) gen2drv,
        int n
    );
        this.vif     = vif;
        this.gen2drv = gen2drv;
        this.n       = n;
    endfunction

    task run();

        Packet pkt;

        repeat(n)
        begin
            gen2drv.get(pkt);

            @(negedge vif.clk);

            vif.pkt_valid   = pkt.pkt_valid;
            vif.pkt_corrupt = pkt.pkt_corrupt;
            vif.pkt_prio    = pkt.pkt_prio;
            vif.pkt_in      = {pkt.dest_addr, pkt.payload};
        end

    endtask

endclass


class router_monitor;

    virtual router_if vif;
    mailbox #(Packet) mon2sb;
    int n;

    function new
    (
        virtual router_if vif,
        mailbox #(Packet) mon2sb,
        int n
    );
        this.vif    = vif;
        this.mon2sb = mon2sb;
        this.n      = n;
    endfunction

    task run();

        Packet         pkt;
        PriorityPacket p_pkt;
        BadPacket      b_pkt;

        repeat(n)
        begin
            @(posedge vif.clk);
            #1;

            if (vif.pkt_corrupt) begin
                b_pkt = new();
                pkt   = b_pkt;
            end
            else if (vif.pkt_prio) begin
                p_pkt = new();
                pkt   = p_pkt;
            end
            else begin
                pkt = new();
            end

            pkt.pkt_valid   = vif.pkt_valid;
            pkt.pkt_corrupt = vif.pkt_corrupt;
            pkt.pkt_prio    = vif.pkt_prio;
            pkt.dest_addr   = vif.pkt_in[9:8];
            pkt.payload     = vif.pkt_in[7:0];

            pkt.port0_out   = vif.port0_out;
            pkt.port1_out   = vif.port1_out;
            pkt.port2_out   = vif.port2_out;
            pkt.port3_out   = vif.port3_out;
            pkt.valid_out   = vif.valid_out;
            pkt.prio_active = vif.prio_active;
            pkt.drop_err    = vif.drop_err;

            mon2sb.put(pkt);
        end

    endtask

endclass


class router_scoreboard;

    mailbox #(Packet) mon2sb;

    bit [7:0] port0_q[$];
    bit [7:0] port1_q[$];
    bit [7:0] port2_q[$];
    bit [7:0] port3_q[$];

    int n;
    int pass = 0;
    int fail = 0;

    int port_hits[4];
    int normal_cnt   = 0;
    int priority_cnt = 0;
    int bad_cnt      = 0;

    function new
    (
        mailbox #(Packet) mon2sb,
        int n
    );
        this.mon2sb = mon2sb;
        this.n      = n;
        for (int i = 0; i < 4; i++)
            port_hits[i] = 0;
    endfunction

    task run();

        Packet    pkt;
        bit [7:0] exp_data;
        bit [7:0] act_data;
        bit [3:0] exp_valid;
        int       tc_id = 0;

        repeat(n)
        begin
            mon2sb.get(pkt);
            tc_id++;

            port_hits[pkt.dest_addr]++;

            if (pkt.pkt_corrupt) begin
                bad_cnt++;
                if ((pkt.drop_err === 1'b1) && (pkt.valid_out === 4'b0000)) begin
                    pass++;
                    if (tc_id <= 12) begin
                        $display(
                            "[TC #%02d PASS] Type=%s | Header_Dest=Port_%0d | Payload=0x%02h | Action=DROPPED (drop_err=%b, valid_out=%04b)",
                            tc_id, pkt.get_type(), pkt.dest_addr, pkt.payload, pkt.drop_err, pkt.valid_out
                        );
                    end
                end
                else begin
                    fail++;
                    $display(
                        "ERROR [TC #%02d]: BadPacket not dropped! drop_err=%b valid_out=%04b",
                        tc_id, pkt.drop_err, pkt.valid_out
                    );
                end
            end
            else begin
                if (pkt.pkt_prio)
                    priority_cnt++;
                else
                    normal_cnt++;

                case (pkt.dest_addr)
                    2'b00: begin
                        port0_q.push_back(pkt.payload);
                        exp_data  = port0_q.pop_front();
                        act_data  = pkt.port0_out;
                        exp_valid = 4'b0001;
                    end
                    2'b01: begin
                        port1_q.push_back(pkt.payload);
                        exp_data  = port1_q.pop_front();
                        act_data  = pkt.port1_out;
                        exp_valid = 4'b0010;
                    end
                    2'b10: begin
                        port2_q.push_back(pkt.payload);
                        exp_data  = port2_q.pop_front();
                        act_data  = pkt.port2_out;
                        exp_valid = 4'b0100;
                    end
                    2'b11: begin
                        port3_q.push_back(pkt.payload);
                        exp_data  = port3_q.pop_front();
                        act_data  = pkt.port3_out;
                        exp_valid = 4'b1000;
                    end
                endcase

                if ((act_data === exp_data) &&
                    (pkt.valid_out === exp_valid) &&
                    (pkt.drop_err === 1'b0) &&
                    (pkt.prio_active === pkt.pkt_prio))
                begin
                    pass++;
                    if (tc_id <= 12) begin
                        $display(
                            "[TC #%02d PASS] Type=%s | Dest=Port_%0d | In=0x%02h | QueueExp=0x%02h | PortOut=0x%02h | valid_out=%04b | prio=%b",
                            tc_id, pkt.get_type(), pkt.dest_addr, pkt.payload, exp_data, act_data, pkt.valid_out, pkt.prio_active
                        );
                    end
                end
                else begin
                    fail++;
                    $display(
                        "ERROR [TC #%02d]: Dest=Port_%0d Exp=0x%02h Act=0x%02h valid_out=%04b",
                        tc_id, pkt.dest_addr, exp_data, act_data, pkt.valid_out
                    );
                end
            end
        end

    endtask

endclass


class router_environment;

    virtual router_if vif;

    mailbox #(Packet) gen2drv;
    mailbox #(Packet) mon2sb;

    router_generator  gen;
    router_driver     drv;
    router_monitor    mon;
    router_scoreboard sb;

    int n;

    function new
    (
        virtual router_if vif,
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
        join
    endtask

    function void report();
        $display("");
        $display("==================================================================");
        $display(" 1x4 PACKET ROUTER - VERIFICATION & TRAFFIC DISTRIBUTION SUMMARY");
        $display("==================================================================");
        $display(" Packet Class Breakdown :");
        $display("   Normal Packets       : %0d", sb.normal_cnt);
        $display("   Priority Packets     : %0d", sb.priority_cnt);
        $display("   Bad Packets (Dropped): %0d", sb.bad_cnt);
        $display("------------------------------------------------------------------");
        $display(" Destination Port Traffic Distribution (Target: Port_0 = 60%%) :");
        $display("   Port 0 (Addr 2'b00)  : %0d packets (%0d%%)", sb.port_hits[0], sb.port_hits[0]);
        $display("   Port 1 (Addr 2'b01)  : %0d packets (%0d%%)", sb.port_hits[1], sb.port_hits[1]);
        $display("   Port 2 (Addr 2'b10)  : %0d packets (%0d%%)", sb.port_hits[2], sb.port_hits[2]);
        $display("   Port 3 (Addr 2'b11)  : %0d packets (%0d%%)", sb.port_hits[3], sb.port_hits[3]);
        $display("------------------------------------------------------------------");
        $display(" 4-Queue Leftover Check : Q0=%0d, Q1=%0d, Q2=%0d, Q3=%0d",
                 sb.port0_q.size(), sb.port1_q.size(), sb.port2_q.size(), sb.port3_q.size());
        $display(" TOTAL PACKETS          : %0d", n);
        $display(" PASS                   : %0d", sb.pass);
        $display(" FAIL                   : %0d", sb.fail);
        $display("==================================================================");
    endfunction

endclass


module tb_top;

    parameter int N = 100;

    router_if intf();

    packet_router_1x4 dut
    (
        .clk         (intf.clk),
        .rst         (intf.rst),
        .pkt_valid   (intf.pkt_valid),
        .pkt_corrupt (intf.pkt_corrupt),
        .pkt_prio    (intf.pkt_prio),
        .pkt_in      (intf.pkt_in),
        .port0_out   (intf.port0_out),
        .port1_out   (intf.port1_out),
        .port2_out   (intf.port2_out),
        .port3_out   (intf.port3_out),
        .valid_out   (intf.valid_out),
        .prio_active (intf.prio_active),
        .drop_err    (intf.drop_err)
    );

    router_environment env;

    initial
    begin
        intf.clk = 0;
        forever #5 intf.clk = ~intf.clk;
    end

    initial
    begin
        $dumpfile("router_waveform.vcd");
        $dumpvars(0, tb_top);

        intf.rst         = 1;
        intf.pkt_valid   = 0;
        intf.pkt_corrupt = 0;
        intf.pkt_prio    = 0;
        intf.pkt_in      = 10'h000;

        repeat(2) @(posedge intf.clk);
        #1;
        intf.rst = 0;

        env = new(intf, N);
        env.run();
        env.report();

        #10;
        $finish;
    end

endmodule

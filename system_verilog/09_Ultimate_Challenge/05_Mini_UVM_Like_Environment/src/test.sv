// 	DUT FILE 
module universal_shift_register
(
    input  logic       clk,
    input  logic       rst,
    input  logic [1:0] sel,
    input  logic       sin_left,
    input  logic       sin_right,
    input  logic [3:0] pdata,
    output logic [3:0] q
);
always_ff @(posedge clk or posedge rst)
begin
    if(rst)
    begin
        q <= 4'b0000;
    end
    else
    begin
        case(sel)         
            2'b00 :
                q <= q;
            2'b01 :
                q <= {sin_left, q[3:1]};
            2'b10 :
                q <= {q[2:0], sin_right};
            2'b11 :
                q <= pdata;
            default :
                q <= q;
        endcase
    end
end
endmodule

// USR Testbench
interface usr_if(input logic clk);
    logic rst;
    logic [1:0] sel;
    logic sin_left;
    logic sin_right;
    logic [3:0] pdata;
    logic [3:0] q;
endinterface
class usr_transaction;
    rand bit [1:0] sel;
    rand bit       sin_left;
    rand bit       sin_right;
    rand bit [3:0] pdata;
         bit [3:0] q;
         bit rst;
       constraint operation_c
    {
        sel dist
        {
            2'b00 := 20,
            2'b01 := 30,
            2'b10 := 30,
            2'b11 := 20
        };
    }
    function void display(string name);
        $display("[%s] rst=%0b sel=%b sin_left=%0b sin_right=%0b pdata=%h q=%h",
      name,rst,sel,sin_left,sin_right,pdata,q);
    endfunction
endclass

class usr_generator;
    mailbox #(usr_transaction) gen2drv;
    int num_transactions;
        function new
    (
        mailbox #(usr_transaction) gen2drv,
        int num_transactions
    );
        this.gen2drv         = gen2drv;
        this.num_transactions = num_transactions;
    endfunction
    task run();
        usr_transaction tr;
        int transaction_no;
        transaction_no = 0;
        repeat(num_transactions)
        begin
            tr = new();
            case(transaction_no)
                0 :
                begin
                    tr.rst       = 0;
                    tr.sel       = 2'b11;
                    tr.pdata     = 4'b1010;
                    tr.sin_left  = 0;
                    tr.sin_right = 0;
                end
                           1 :
                begin
                    tr.rst       = 0;
                    tr.sel       = 2'b00;
                    tr.pdata     = 0;
                    tr.sin_left  = 0;
                    tr.sin_right = 0;
                end
                2 :
                begin
                    tr.rst       = 0;
                    tr.sel       = 2'b01;
                    tr.sin_left  = 1;
                    tr.sin_right = 0;
                    tr.pdata     = 0;
                end
                3 :
                begin
                    tr.rst       = 0;
                    tr.sel       = 2'b10;
                    tr.sin_left  = 0;
                    tr.sin_right = 1;
                    tr.pdata     = 0;
                end
                4 :
                begin
                    tr.rst       = 0;
                    tr.sel       = 2'b11;
                    tr.pdata     = 4'b0101;
                    tr.sin_left  = 0;
                    tr.sin_right = 0;
                end
              5:
                begin
                    tr.rst       = 0;
                    tr.sel       = 2'b00;
                end
                6 :
                begin
                    tr.rst       = 0;
                    tr.sel       = 2'b01;	
                    tr.sin_left  = 0;
                end
                7 :
                begin
                    tr.rst       = 0;
                    tr.sel       = 2'b10;
                    tr.sin_right = 1;
                end
                default :
                begin
                    if(!tr.randomize())
                        $display("Randomization Failed");
                    tr.rst = 0;
                end
   endcase
            tr.display("GENERATOR");
            gen2drv.put(tr);
            transaction_no++;
        end
    endtask
endclass

class usr_driver;
    virtual usr_if vif;
    mailbox #(usr_transaction) gen2drv;
    int num_transactions;
    function new
    (
        virtual usr_if vif,
        mailbox #(usr_transaction) gen2drv,
        int num_transactions
    );
        this.vif = vif;
        this.gen2drv = gen2drv;
        this.num_transactions = num_transactions;
    endfunction
    task run();
usr_transaction tr;
        repeat(num_transactions)
        begin
            gen2drv.get(tr);
            @(negedge vif.clk);
            vif.rst       <= tr.rst;
            vif.sel       <= tr.sel;
            vif.sin_left  <= tr.sin_left;
            vif.sin_right <= tr.sin_right;
            vif.pdata     <= tr.pdata;
            tr.display("DRIVER");
        end
        @(negedge vif.clk);
        vif.sel       <= 2'b00;
        vif.sin_left  <= 0;
        vif.sin_right <= 0;
        vif.pdata     <= 0;
    endtask
endclass
class usr_monitor;
    virtual usr_if vif;
    mailbox #(usr_transaction) mon2sb;
    mailbox #(usr_transaction) mon2cov;
       function new
    (
        virtual usr_if vif,
        mailbox #(usr_transaction) mon2sb,
        mailbox #(usr_transaction) mon2cov
    );

        this.vif     = vif;
        this.mon2sb  = mon2sb;
        this.mon2cov = mon2cov;
    endfunction   
    task run();
        usr_transaction tr;
        forever
        begin
            @(posedge vif.clk);
            tr = new();
            tr.rst       = vif.rst;
            tr.sel       = vif.sel;
            tr.sin_left  = vif.sin_left;
            tr.sin_right = vif.sin_right;
            tr.pdata     = vif.pdata;
            tr.q         = vif.q;
            tr.display("MONITOR");
            mon2sb.put(tr);
            mon2cov.put(tr);
        end
    endtask
endclass
class usr_scoreboard;
    mailbox #(usr_transaction) mon2sb;
    bit [3:0] expected_q;
    integer pass_count;
    integer fail_count;
    function new(mailbox #(usr_transaction) mon2sb);
        this.mon2sb = mon2sb;
        expected_q = 4'b0000;
        pass_count = 0;
        fail_count = 0;
    endfunction   
    task run();
        usr_transaction tr;
        forever
        begin
            mon2sb.get(tr);
            if(tr.rst)
            begin
                expected_q = 4'b0000;
            end
            else
            begin
                case(tr.sel)
                    2'b00 :                        expected_q = expected_q;
                    2'b01 :
                        expected_q = {tr.sin_left,
                                      expected_q[3:1]};

                                        2'b10 :
                        expected_q = {expected_q[2:0],
                                      tr.sin_right};

                    2'b11 :
                        expected_q = tr.pdata;
                endcase
            end
            if(tr.q == expected_q)
            begin
                pass_count++;
                $display("------------------------------------------------");
                $display("PASS");
                $display("Expected = %b",expected_q);
                $display("Actual   = %b",tr.q);
                $display("------------------------------------------------");
            end
            else
            begin
                fail_count++;
                $display("------------------------------------------------");
                $display("FAIL");
                $display("Expected = %b",expected_q);
                $display("Actual   = %b",tr.q);
                $display("------------------------------------------------");
            end
        end
    endtask
endclass

class usr_coverage;
    mailbox #(usr_transaction) mon2cov;
    usr_transaction tr;
        covergroup usr_cg;
        option.per_instance = 1;
        cp_rst : coverpoint tr.rst;
        cp_sel : coverpoint tr.sel
        {
            bins hold     = {2'b00};
            bins shift_r  = {2'b01};
            bins shift_l  = {2'b10};
            bins load     = {2'b11};
        }
        cp_sin_left : coverpoint tr.sin_left;
        cp_sin_right : coverpoint tr.sin_right;
        cp_pdata : coverpoint tr.pdata
        {
            bins all_values[] = {[0:15]};
        }
        cp_q : coverpoint tr.q
        {
            bins all_values[] = {[0:15]};
        }
        cross_sel_left  : cross cp_sel,
                                cp_sin_left;
        cross_sel_right : cross cp_sel,
                                cp_sin_right;
        cross_sel_pdata : cross cp_sel,
                                cp_pdata;
    endgroup
    function new(mailbox #(usr_transaction) mon2cov);
        this.mon2cov = mon2cov;
        usr_cg = new();
    endfunction
    task run();
        forever
        begin
            mon2cov.get(tr);
            usr_cg.sample();
        end
    endtask
endclass
class usr_environment;
    virtual usr_if vif;
    mailbox #(usr_transaction) gen2drv;
    mailbox #(usr_transaction) mon2sb;
    mailbox #(usr_transaction) mon2cov;
    usr_generator  gen;
    usr_driver     drv;
    usr_monitor    mon;
    usr_scoreboard sb;
    usr_coverage   cov;
    int num_transactions;
    function new
    (
        virtual usr_if vif,
        int num_transactions = 100
    );
        this.vif              = vif;
        this.num_transactions = num_transactions;
        gen2drv = new();
        mon2sb  = new();
        mon2cov = new();
        gen = new
        (
            gen2drv,
            num_transactions
        );
        drv = new
        (
            vif,
            gen2drv,
            num_transactions
        );
        mon = new
        (
            vif,
            mon2sb,
            mon2cov
        );
        sb = new
        (
            mon2sb
        );
        cov = new
        (
            mon2cov
        );
    endfunction
    task run();
        fork
            mon.run();
            sb.run();
            cov.run();
        join_none
        fork
            gen.run();
            drv.run();
        join        
        repeat(3)
            @(posedge vif.clk);
    endtask
    function void report();
        real coverage_percentage;
        coverage_percentage = cov.usr_cg.get_coverage();
        $display("");
        $display("=================================================");
        $display(" UNIVERSAL SHIFT REGISTER VERIFICATION REPORT");
        $display("=================================================");
        $display("Total Transactions = %0d",
                 sb.pass_count + sb.fail_count);
        $display("PASS Count         = %0d", sb.pass_count);
        $display("FAIL Count         = %0d", sb.fail_count);
        $display("Functional Coverage= %0.2f%%",
                 coverage_percentage);
        if(sb.fail_count == 0)
        begin
            $display("FINAL STATUS       = TEST PASSED");
        end
        else
        begin
            $display("FINAL STATUS       = TEST FAILED");
        end
        $display("=================================================");
        $display("");
    endfunction
endclass
module tb_universal_shift_register;
    logic clk;
    usr_if usr_intf(clk);
    usr_environment env;
    parameter int NUM_TRANSACTIONS = 100;
    universal_shift_register dut
    (
        .clk       (usr_intf.clk),
        .rst       (usr_intf.rst),
        .sel       (usr_intf.sel),
        .sin_left  (usr_intf.sin_left),
        .sin_right (usr_intf.sin_right),
        .pdata     (usr_intf.pdata),
        .q         (usr_intf.q)
    );
    initial
    begin
        clk = 1'b0;
        forever
            #5 clk = ~clk;
    end    
    initial
    begin
        usr_intf.rst       = 1'b1;
        usr_intf.sel       = 2'b00;
        usr_intf.sin_left  = 1'b0;
        usr_intf.sin_right = 1'b0;
        usr_intf.pdata     = 4'b0000;        
        repeat(2)
            @(posedge clk);        
        @(negedge clk);
        usr_intf.rst = 1'b0;
        $display("");
        $display("=================================================");
        $display(" RESET DEASSERTED — VERIFICATION STARTED");
        $display("=================================================");
        $display("");
    end   
    initial
    begin
        wait(usr_intf.rst == 1'b0);        
        env = new
        (
            usr_intf,
            NUM_TRANSACTIONS
        );
        env.run();
        env.report();
        $display("[%0t] Simulation completed successfully.",
                 $time);
        $finish;
    end
    property p_reset_clears_q;
        @(posedge clk)
        usr_intf.rst |=> (usr_intf.q == 4'b0000);
endproperty
    a_reset_clears_q:
        assert property(p_reset_clears_q)
            $display("[%0t] ASSERTION PASS: Reset cleared q.",
                     $time);
        else
            $error("[%0t] ASSERTION FAIL: q was not cleared by reset.",
                   $time);
    property p_hold_operation;
        @(posedge clk)
        disable iff(usr_intf.rst)
        (usr_intf.sel == 2'b00)
        |=>
        (usr_intf.q == $past(usr_intf.q));
    endproperty
    a_hold_operation:
        assert property(p_hold_operation)
            $display("[%0t] ASSERTION PASS: Hold operation.",
                     $time);
        else
            $error("[%0t] ASSERTION FAIL: Hold operation incorrect.",
                   $time);
    property p_shift_right_operation;
        @(posedge clk)
        disable iff(usr_intf.rst)
        (usr_intf.sel == 2'b01)
        |=>
        (
            usr_intf.q ==
            {
                $past(usr_intf.sin_left),
                $past(usr_intf.q[3:1])
            }
        );
endproperty
    a_shift_right_operation:
        assert property(p_shift_right_operation)
            $display("[%0t] ASSERTION PASS: Shift-right operation.",
                     $time);
        else
            $error("[%0t] ASSERTION FAIL: Shift-right operation incorrect.",
                   $time);
    property p_shift_left_operation;
        @(posedge clk)
        disable iff(usr_intf.rst)
        (usr_intf.sel == 2'b10)
        |=>
        (
            usr_intf.q ==
            {
                $past(usr_intf.q[2:0]),
                $past(usr_intf.sin_right)
            }
        );
    endproperty
    a_shift_left_operation:
        assert property(p_shift_left_operation)
            $display("[%0t] ASSERTION PASS: Shift-left operation.",
                     $time);
        else
            $error("[%0t] ASSERTION FAIL: Shift-left operation incorrect.",
                   $time);
    property p_parallel_load_operation;
        @(posedge clk)
        disable iff(usr_intf.rst)
        (usr_intf.sel == 2'b11)
        |=>
        (usr_intf.q == $past(usr_intf.pdata));
    endproperty
    a_parallel_load_operation:
        assert property(p_parallel_load_operation)
            $display("[%0t] ASSERTION PASS: Parallel-load operation.",
                     $time);
        else
            $error("[%0t] ASSERTION FAIL: Parallel-load operation incorrect.",
                   $time);
    property p_q_not_unknown;
        @(posedge clk)
        disable iff(usr_intf.rst)
        !$isunknown(usr_intf.q);
    endproperty
    a_q_not_unknown:
        assert property(p_q_not_unknown)
        else
            $error("[%0t] ASSERTION FAIL: q contains X or Z.",
                   $time);
    initial
    begin
        #5000;
        $error("Simulation timeout occurred.");
        $finish;
    end
endmodule
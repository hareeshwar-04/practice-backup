`include "tb_pkg.sv"

class scoreboard;

mailbox #(transaction) drv2scb , mon2scb;


function new(mailbox #(transaction) drv2scb , mailbox #(transaction) mon2scb);
        
        this.drv2scb = drv2scb;
        this.mon2scb = mon2scb;

endfunction

task run();
    transaction in_tr , out_tr;
    logic [WIDTH-1:0] exp_result;
    logic             exp_carry;
    logic             exp_zero;
    logic             exp_valid;
    logic [WIDTH:0]   temp;
    forever begin
        drv2scb.get(in_tr);
        mon2scb.get(out_tr);
        temp = '0;
        exp_valid = 1;

    case (in_tr.opcode)

        // ADD
        3'b000: begin
            temp       = in_tr.a + in_tr.b;
            exp_result = temp[WIDTH-1:0];
            exp_carry  = temp[WIDTH];
            exp_zero   = (exp_result == 0);
        end

        // SUB
        3'b001: begin
            temp       = in_tr.a - in_tr.b;
            exp_result = temp[WIDTH-1:0];
            exp_carry  = temp[WIDTH];
            exp_zero   = (exp_result == 0);
        end

        // AND
        3'b010: begin
            exp_result = in_tr.a & in_tr.b;
            exp_carry  = 0;
            exp_zero   = (exp_result == 0);
        end

        // OR
        3'b011: begin
            exp_result = in_tr.a | in_tr.b;
            exp_carry  = 0;
            exp_zero   = (exp_result == 0);
        end

        // XOR
        3'b100: begin
            exp_result = in_tr.a ^ in_tr.b;
            exp_carry  = 0;
            exp_zero   = (exp_result == 0);
        end

        // MUL
        3'b101: begin
            exp_result = in_tr.a * in_tr.b;
            exp_carry  = 0;
            exp_zero   = (exp_result == 0);
        end

        // NOT A
        3'b110: begin
            exp_result = ~in_tr.a;
            exp_carry  = 0;
            exp_zero   = (exp_result == 0);
        end

        // Invalid opcode
        default: begin
            exp_result = '0;
            exp_carry  = 0;
            exp_zero   = 1;
            exp_valid  = 0;
        end

    endcase

    if (out_tr.result == exp_result &&
    out_tr.carry  == exp_carry  &&
    out_tr.zero   == exp_zero   &&
    out_tr.valid  == exp_valid)
    begin
        $display("[PASS] A=%0d B=%0d OPCODE=%0b RESULT=%0d",
         in_tr.a, in_tr.b, in_tr.opcode, out_tr.result);
    end
    else begin
        $display("[FAIL]");
        $display("Expected: RESULT=%0d CARRY=%0b ZERO=%0b VALID=%0b",
                exp_result, exp_carry, exp_zero, exp_valid);
        $display("Actual  : RESULT=%0d CARRY=%0b ZERO=%0b VALID=%0b",
                out_tr.result, out_tr.carry, out_tr.zero, out_tr.valid);
    end
        end 
        $display("-------------------");
        $display("Scoreboard finished");
        $display("-------------------");
    endtask

endclass
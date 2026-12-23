`timescale 1ns / 1ps

// RV32I Integer ALU & Branch Comparator
// Uses explicit if/else for SRL/SRA to avoid ternary unsigned coercion.
module rv32i_alu (
    input  logic [6:0]  opcode,
    input  logic [2:0]  funct3,
    input  logic [6:0]  funct7,
    input  logic [31:0] rs1_val,
    input  logic [31:0] rs2_val,
    input  logic [31:0] imm_i,
    output logic [31:0] alu_out,
    output logic        take_branch
);
    import luxcore_pkg::*;

    logic        is_op_imm;
    logic        is_op;
    logic [31:0] alu_b;
    logic [4:0]  shamt;
    logic signed [31:0] rs1_s;
    logic signed [31:0] rs2_s;
    logic signed [31:0] alu_b_s;

    always_comb begin
        is_op_imm = (opcode == OPC_OP_IMM);
        is_op     = (opcode == OPC_OP);
        alu_b     = is_op_imm ? imm_i : rs2_val;
        shamt     = alu_b[4:0];
        rs1_s     = $signed(rs1_val);
        rs2_s     = $signed(rs2_val);
        alu_b_s   = $signed(alu_b);

        alu_out = 32'd0;
        case (funct3)
            3'b000: alu_out = (is_op && funct7[5]) ? (rs1_val - alu_b) : (rs1_val + alu_b); // ADD/SUB/ADDI
            3'b001: alu_out = rs1_val << shamt;                                             // SLL/SLLI
            3'b010: alu_out = {31'd0, rs1_s < alu_b_s};                                     // SLT/SLTI
            3'b011: alu_out = {31'd0, rs1_val < alu_b};                                     // SLTU/SLTIU
            3'b100: alu_out = rs1_val ^ alu_b;                                              // XOR/XORI
            3'b101: begin                                                                   // SRL/SRA
                if (funct7[5]) alu_out = $unsigned(rs1_s >>> shamt);
                else           alu_out = rs1_val >> shamt;
            end
            3'b110: alu_out = rs1_val | alu_b;                                              // OR/ORI
            3'b111: alu_out = rs1_val & alu_b;                                              // AND/ANDI
            default: alu_out = 32'd0;
        endcase
    end

    always_comb begin
        take_branch = 1'b0;
        if (opcode == OPC_BRANCH) begin
            case (funct3)
                3'b000: take_branch = (rs1_val == rs2_val); // BEQ
                3'b001: take_branch = (rs1_val != rs2_val); // BNE
                3'b100: take_branch = (rs1_s <  rs2_s);     // BLT
                3'b101: take_branch = (rs1_s >= rs2_s);     // BGE
                3'b110: take_branch = (rs1_val <  rs2_val); // BLTU
                3'b111: take_branch = (rs1_val >= rs2_val); // BGEU
                default: take_branch = 1'b0;
            endcase
        end
    end
endmodule

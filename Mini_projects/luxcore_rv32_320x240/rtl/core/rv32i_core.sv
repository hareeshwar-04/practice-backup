`timescale 1ns / 1ps

// Single-Cycle 32-bit RV32I Processor Core (top wrapper)
// - Synchronous Instruction BRAM fetch (zero wait-state via next_pc address)
// - 1-cycle stall on synchronous BRAM loads (LB/LH/LW/LBU/LHU)
// - Multi-cycle custom-0 coprocessor handshake (ray_valid / ray_ready)
module rv32i_core (
    input  logic        clk,
    input  logic        rst,

    // Instruction memory (synchronous BRAM, word-aligned addr)
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,

    // Data / MMIO memory bus
    output logic        dmem_re,
    output logic        dmem_we,
    output logic [3:0]  dmem_wstrb,
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    input  logic [31:0] dmem_rdata,
    input  logic        dmem_is_sync_rd,

    // Custom-0 coprocessor interface (RAY.ATTEN / RAY.DIST / RGB.ADD)
    output logic        ray_valid,
    output logic [2:0]  ray_funct3,
    output logic [31:0] ray_rs1,
    output logic [31:0] ray_rs2,
    input  logic        ray_ready,
    input  logic [31:0] ray_result,

    // Debug / verification visibility
    output logic [31:0] dbg_pc,
    output logic        dbg_retire
);
    import luxcore_pkg::*;

    logic [31:0] pc, next_pc, pc_plus4;
    logic [31:0] instr;
    logic        load_phase;

    assign instr  = imem_rdata;
    assign dbg_pc = pc;

    // Instruction decode fields
    logic [6:0] opcode, funct7;
    logic [4:0] rd, rs1, rs2;
    logic [2:0] funct3;

    assign opcode = instr[6:0];
    assign rd     = instr[11:7];
    assign funct3 = instr[14:12];
    assign rs1    = instr[19:15];
    assign rs2    = instr[24:20];
    assign funct7 = instr[31:25];

    // Sub-module wires
    logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;
    logic [31:0] rs1_val, rs2_val;
    logic [31:0] alu_out;
    logic        take_branch;
    logic [31:0] load_val;

    logic        is_load, is_store, is_custom0, is_ray_mc;
    logic [31:0] eff_addr;
    logic        stall_load, stall_ray, stall;
    logic        reg_we;
    logic [31:0] wb_data;

    // Sub-module 1: immediate generator
    rv32i_imm_gen u_imm (
        .instr (instr),
        .imm_i (imm_i),
        .imm_s (imm_s),
        .imm_b (imm_b),
        .imm_u (imm_u),
        .imm_j (imm_j)
    );

    // Sub-module 2: 32x32 register file (x0 hardwired to 0)
    rv32i_regfile u_rf (
        .clk      (clk),
        .rst      (rst),
        .rs1_addr (rs1),
        .rs2_addr (rs2),
        .rs1_data (rs1_val),
        .rs2_data (rs2_val),
        .we       (!stall && reg_we),
        .rd_addr  (rd),
        .rd_data  (wb_data)
    );

    // Sub-module 3: ALU & branch comparator
    rv32i_alu u_alu (
        .opcode      (opcode),
        .funct3      (funct3),
        .funct7      (funct7),
        .rs1_val     (rs1_val),
        .rs2_val     (rs2_val),
        .imm_i       (imm_i),
        .alu_out     (alu_out),
        .take_branch (take_branch)
    );

    // Instruction class flags & effective address
    assign is_load    = (opcode == OPC_LOAD);
    assign is_store   = (opcode == OPC_STORE);
    assign is_custom0 = (opcode == OPC_CUSTOM0) && (funct7 == 7'b0000000);
    assign is_ray_mc  = is_custom0 && (funct3 == F3_RAY_ATTEN || funct3 == F3_RAY_DIST);

    assign eff_addr  = is_store ? (rs1_val + imm_s) : (rs1_val + imm_i);
    assign dmem_addr = eff_addr;
    assign dmem_re   = is_load && !rst;
    assign dmem_we   = is_store && !rst;

    // Sub-module 4: load/store alignment & sign/zero extension
    rv32i_lsu_align u_lsu (
        .is_store   (is_store),
        .funct3     (funct3),
        .addr_lsb   (eff_addr[1:0]),
        .store_src  (rs2_val),
        .load_raw   (dmem_rdata),
        .dmem_wstrb (dmem_wstrb),
        .dmem_wdata (dmem_wdata),
        .load_val   (load_val)
    );

    // Stall logic: 1-cycle sync BRAM load stall + multi-cycle ray engine stall
    assign stall_load = is_load && dmem_is_sync_rd && !load_phase;
    assign stall_ray  = is_ray_mc && !ray_ready;
    assign stall      = stall_load || stall_ray;

    // Coprocessor interface
    assign ray_valid  = is_custom0 && !rst;
    assign ray_funct3 = funct3;
    assign ray_rs1    = rs1_val;
    assign ray_rs2    = rs2_val;

    // Next-PC logic (hold imem_addr on pc during stall so instr stays valid)
    assign pc_plus4 = pc + 32'd4;
    always_comb begin
        next_pc = pc_plus4;
        if (opcode == OPC_JAL)       next_pc = pc + imm_j;
        else if (opcode == OPC_JALR) next_pc = (rs1_val + imm_i) & ~32'd1;
        else if (take_branch)        next_pc = pc + imm_b;
    end
    assign imem_addr = rst ? 32'd0 : (stall ? pc : next_pc);

    // Writeback mux
    always_comb begin
        reg_we  = 1'b0;
        wb_data = 32'd0;
        case (opcode)
            OPC_LUI:     begin reg_we = 1'b1;        wb_data = imm_u;      end
            OPC_AUIPC:   begin reg_we = 1'b1;        wb_data = pc + imm_u; end
            OPC_JAL:     begin reg_we = 1'b1;        wb_data = pc_plus4;   end
            OPC_JALR:    begin reg_we = 1'b1;        wb_data = pc_plus4;   end
            OPC_OP_IMM:  begin reg_we = 1'b1;        wb_data = alu_out;    end
            OPC_OP:      begin reg_we = 1'b1;        wb_data = alu_out;    end
            OPC_LOAD:    begin reg_we = !stall_load; wb_data = load_val;   end
            OPC_CUSTOM0: begin
                if (is_custom0) begin
                    reg_we  = is_ray_mc ? ray_ready : 1'b1;
                    wb_data = ray_result;
                end
            end
            default: begin reg_we = 1'b0; wb_data = 32'd0; end
        endcase
    end

    assign dbg_retire = !rst && !stall;

    always_ff @(posedge clk) begin
        if (rst) begin
            pc         <= 32'd0;
            load_phase <= 1'b0;
        end else begin
            load_phase <= stall_load;
            if (!stall) pc <= next_pc;
        end
    end
endmodule

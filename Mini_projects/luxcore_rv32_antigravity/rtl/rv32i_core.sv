`timescale 1ns / 1ps

// Single-cycle 32-bit RV32I processor core with:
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
    input  logic        dmem_is_sync_rd, // 1 if load target has 1-cycle BRAM read latency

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
    logic [31:0] regs [0:31];

    // Synchronous IMEM output holds instr at pc
    assign instr  = imem_rdata;
    assign dbg_pc = pc;

    // Decode fields
    logic [6:0] opcode, funct7;
    logic [4:0] rd, rs1, rs2;
    logic [2:0] funct3;

    assign opcode = instr[6:0];
    assign rd     = instr[11:7];
    assign funct3 = instr[14:12];
    assign rs1    = instr[19:15];
    assign rs2    = instr[24:20];
    assign funct7 = instr[31:25];

    // Immediates
    logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;
    assign imm_i = {{20{instr[31]}}, instr[31:20]};
    assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    assign imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    assign imm_u = {instr[31:12], 12'b0};
    assign imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    // Register reads (x0 hardwired to 0)
    logic [31:0] rs1_val, rs2_val;
    assign rs1_val = (rs1 == 5'd0) ? 32'd0 : regs[rs1];
    assign rs2_val = (rs2 == 5'd0) ? 32'd0 : regs[rs2];

    // ALU
    logic [31:0] alu_b, alu_out;
    logic        is_op_imm, is_op;
    assign is_op_imm = (opcode == OPC_OP_IMM);
    assign is_op     = (opcode == OPC_OP);
    assign alu_b     = is_op_imm ? imm_i : rs2_val;

    always_comb begin
        alu_out = 32'd0;
        case (funct3)
            3'b000: alu_out = (is_op && funct7[5]) ? (rs1_val - alu_b) : (rs1_val + alu_b); // ADD/SUB/ADDI
            3'b001: alu_out = rs1_val << alu_b[4:0];                                        // SLL/SLLI
            3'b010: alu_out = {31'd0, $signed(rs1_val) < $signed(alu_b)};                   // SLT/SLTI
            3'b011: alu_out = {31'd0, rs1_val < alu_b};                                     // SLTU/SLTIU
            3'b100: alu_out = rs1_val ^ alu_b;                                              // XOR/XORI
            3'b101: begin // SRL/SRA (avoid ternary unsigned coercion!)
                if (funct7[5]) alu_out = $unsigned($signed(rs1_val) >>> alu_b[4:0]);
                else           alu_out = rs1_val >> alu_b[4:0];
            end
            3'b110: alu_out = rs1_val | alu_b;                                              // OR/ORI
            3'b111: alu_out = rs1_val & alu_b;                                              // AND/ANDI
            default: alu_out = 32'd0;
        endcase
    end

    // Branch comparator
    logic take_branch;
    always_comb begin
        take_branch = 1'b0;
        if (opcode == OPC_BRANCH) begin
            case (funct3)
                3'b000: take_branch = (rs1_val == rs2_val);                   // BEQ
                3'b001: take_branch = (rs1_val != rs2_val);                   // BNE
                3'b100: take_branch = ($signed(rs1_val) <  $signed(rs2_val)); // BLT
                3'b101: take_branch = ($signed(rs1_val) >= $signed(rs2_val)); // BGE
                3'b110: take_branch = (rs1_val <  rs2_val);                   // BLTU
                3'b111: take_branch = (rs1_val >= rs2_val);                   // BGEU
                default: take_branch = 1'b0;
            endcase
        end
    end

    // Instruction class flags
    logic is_load, is_store, is_custom0, is_ray_mc;
    assign is_load    = (opcode == OPC_LOAD);
    assign is_store   = (opcode == OPC_STORE);
    assign is_custom0 = (opcode == OPC_CUSTOM0) && (funct7 == 7'b0000000);
    assign is_ray_mc  = is_custom0 && (funct3 == F3_RAY_ATTEN || funct3 == F3_RAY_DIST);

    // Load/Store address & byte strobes
    logic [31:0] eff_addr;
    assign eff_addr   = is_store ? (rs1_val + imm_s) : (rs1_val + imm_i);
    assign dmem_addr  = eff_addr;
    assign dmem_re    = is_load && !rst;
    assign dmem_we    = is_store && !rst;

    always_comb begin
        dmem_wstrb = 4'b0000;
        dmem_wdata = rs2_val;
        if (is_store) begin
            case (funct3)
                3'b000: begin // SB
                    dmem_wdata = rs2_val << {eff_addr[1:0], 3'b000};
                    dmem_wstrb = 4'b0001 << eff_addr[1:0];
                end
                3'b001: begin // SH
                    dmem_wdata = eff_addr[1] ? {rs2_val[15:0], 16'b0} : {16'b0, rs2_val[15:0]};
                    dmem_wstrb = eff_addr[1] ? 4'b1100 : 4'b0011;
                end
                3'b010: begin // SW
                    dmem_wdata = rs2_val;
                    dmem_wstrb = 4'b1111;
                end
                default: dmem_wstrb = 4'b0000;
            endcase
        end
    end

    // Load data alignment & sign/zero extension
    logic [31:0] load_shifted, load_val;
    assign load_shifted = dmem_rdata >> {eff_addr[1:0], 3'b000};
    always_comb begin
        case (funct3)
            3'b000:  load_val = {{24{load_shifted[7]}},  load_shifted[7:0]};   // LB
            3'b001:  load_val = {{16{load_shifted[15]}}, load_shifted[15:0]};  // LH
            3'b010:  load_val = dmem_rdata;                                     // LW
            3'b100:  load_val = {24'b0, load_shifted[7:0]};                     // LBU
            3'b101:  load_val = {16'b0, load_shifted[15:0]};                    // LHU
            default: load_val = dmem_rdata;
        endcase
    end

    // Stall logic:
    // 1) Synchronous BRAM load requires 1 extra cycle (load_phase: 0->1 stalls, 1->0 retires)
    // 2) Multi-cycle ray instructions stall while !ray_ready
    logic load_phase;
    logic stall_load, stall_ray, stall;

    assign stall_load = is_load && dmem_is_sync_rd && !load_phase;
    assign stall_ray  = is_ray_mc && !ray_ready;
    assign stall      = stall_load || stall_ray;

    // Coprocessor interface
    assign ray_valid  = is_custom0 && !rst;
    assign ray_funct3 = funct3;
    assign ray_rs1    = rs1_val;
    assign ray_rs2    = rs2_val;

    // Next PC calculation
    assign pc_plus4 = pc + 32'd4;
    always_comb begin
        next_pc = pc_plus4;
        if (opcode == OPC_JAL) begin
            next_pc = pc + imm_j;
        end else if (opcode == OPC_JALR) begin
            next_pc = (rs1_val + imm_i) & ~32'd1;
        end else if (take_branch) begin
            next_pc = pc + imm_b;
        end
    end

    // Hold IMEM address steady while stalled or in reset so instr stays valid!
    assign imem_addr = rst ? 32'd0 : (stall ? pc : next_pc);

    // Register writeback mux
    logic        reg_we;
    logic [31:0] wb_data;
    always_comb begin
        reg_we  = 1'b0;
        wb_data = 32'd0;
        case (opcode)
            OPC_LUI:     begin reg_we = 1'b1; wb_data = imm_u;      end
            OPC_AUIPC:   begin reg_we = 1'b1; wb_data = pc + imm_u; end
            OPC_JAL:     begin reg_we = 1'b1; wb_data = pc_plus4;   end
            OPC_JALR:    begin reg_we = 1'b1; wb_data = pc_plus4;   end
            OPC_OP_IMM:  begin reg_we = 1'b1; wb_data = alu_out;    end
            OPC_OP:      begin reg_we = 1'b1; wb_data = alu_out;    end
            OPC_LOAD:    begin reg_we = !stall_load; wb_data = load_val; end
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

    integer i;
    always_ff @(posedge clk) begin
        if (rst) begin
            pc         <= 32'd0;
            load_phase <= 1'b0;
            for (i = 0; i < 32; i = i + 1) regs[i] <= 32'd0;
        end else begin
            if (stall_load) begin
                load_phase <= 1'b1;
            end else begin
                load_phase <= 1'b0;
            end

            if (!stall) begin
                pc <= next_pc;
                if (reg_we && rd != 5'd0) begin
                    regs[rd] <= wb_data;
                end
            end
        end
    end
endmodule

`timescale 1ns / 1ps

// RV32I Load/Store Byte-Lane Alignment & Sign/Zero Extension Unit
module rv32i_lsu_align (
    input  logic        is_store,
    input  logic [2:0]  funct3,
    input  logic [1:0]  addr_lsb,
    input  logic [31:0] store_src,
    input  logic [31:0] load_raw,

    output logic [3:0]  dmem_wstrb,
    output logic [31:0] dmem_wdata,
    output logic [31:0] load_val
);
    logic [4:0]  byte_shift;
    logic [31:0] load_shifted;

    always_comb begin
        byte_shift = {addr_lsb, 3'b000};

        // Store byte-lane shifter & write strobe generator
        dmem_wstrb = 4'b0000;
        dmem_wdata = store_src;
        if (is_store) begin
            case (funct3)
                3'b000: begin // SB
                    dmem_wdata = store_src << byte_shift;
                    dmem_wstrb = 4'b0001 << addr_lsb;
                end
                3'b001: begin // SH
                    dmem_wdata = addr_lsb[1] ? {store_src[15:0], 16'b0} : {16'b0, store_src[15:0]};
                    dmem_wstrb = addr_lsb[1] ? 4'b1100 : 4'b0011;
                end
                3'b010: begin // SW
                    dmem_wdata = store_src;
                    dmem_wstrb = 4'b1111;
                end
                default: dmem_wstrb = 4'b0000;
            endcase
        end

        // Load byte/halfword alignment & sign/zero extension
        load_shifted = load_raw >> byte_shift;
        case (funct3)
            3'b000:  load_val = {{24{load_shifted[7]}},  load_shifted[7:0]};  // LB
            3'b001:  load_val = {{16{load_shifted[15]}}, load_shifted[15:0]}; // LH
            3'b010:  load_val = load_raw;                                      // LW
            3'b100:  load_val = {24'b0, load_shifted[7:0]};                    // LBU
            3'b101:  load_val = {16'b0, load_shifted[15:0]};                   // LHU
            default: load_val = load_raw;
        endcase
    end
endmodule

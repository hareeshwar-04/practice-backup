`timescale 1ns / 1ps

// LuxCore-RV32 Shared Package
// Single source of truth for opcodes, material codes, dimensions,
// memory map top-nibble regions, and RGB332 saturating blend helper.
package luxcore_pkg;
    // RV32I base opcodes
    localparam logic [6:0] OPC_LUI      = 7'b0110111;
    localparam logic [6:0] OPC_AUIPC    = 7'b0010111;
    localparam logic [6:0] OPC_JAL      = 7'b1101111;
    localparam logic [6:0] OPC_JALR     = 7'b1100111;
    localparam logic [6:0] OPC_BRANCH   = 7'b1100011;
    localparam logic [6:0] OPC_LOAD     = 7'b0000011;
    localparam logic [6:0] OPC_STORE    = 7'b0100011;
    localparam logic [6:0] OPC_OP_IMM   = 7'b0010011;
    localparam logic [6:0] OPC_OP       = 7'b0110011;
    localparam logic [6:0] OPC_MISC_MEM = 7'b0001111;
    localparam logic [6:0] OPC_SYSTEM   = 7'b1110011;
    localparam logic [6:0] OPC_CUSTOM0  = 7'b0001011;

    // custom-0 funct3 encodings (funct7 = 7'b0000000)
    localparam logic [2:0] F3_RAY_ATTEN = 3'b000;
    localparam logic [2:0] F3_RAY_DIST  = 3'b001;
    localparam logic [2:0] F3_RGB_ADD   = 3'b010;

    // Material types (40x30 grid, 2 bits per tile)
    localparam logic [1:0] MAT_AIR      = 2'b00;
    localparam logic [1:0] MAT_DRYWALL  = 2'b01;
    localparam logic [1:0] MAT_CONCRETE = 2'b10;
    localparam logic [1:0] MAT_MIRROR   = 2'b11;

    // Dimensions (320x240 @ 8-bit, 2x integer upscale to 640x480; 8x8 px per tile)
    localparam int FB_W    = 320;
    localparam int FB_H    = 240;
    localparam int GRID_W  = 40;
    localparam int GRID_H  = 30;
    localparam int GRID_SZ = GRID_W * GRID_H; // 1200

    // Memory map top-nibble regions (addr[31:28])
    localparam logic [3:0] REG_MEM = 4'h0; // 0x0000_0000 IMEM (32KB), 0x0001_0000 DMEM (16KB)
    localparam logic [3:0] REG_VGA = 4'h1; // 0x1000_0000 FB (76.8KB), 0x1002_0000 CLUT, 0x1003_0000 HUD
    localparam logic [3:0] REG_RAY = 4'h2; // 0x2000_0000 Grid, 0x2000_0800 RAY_CFG
    localparam logic [3:0] REG_IO  = 4'h3; // 0x3000_0000 SW/BTN/LED/SEG7/CYCLES/UART/VBLANK/FB_CTRL

    // Helper: RGB332 saturating channel-wise add
    function automatic logic [7:0] rgb332_sat_add(input logic [7:0] a, input logic [7:0] b);
        logic [3:0] r_sum;
        logic [3:0] g_sum;
        logic [2:0] b_sum;
        logic [2:0] r_out;
        logic [2:0] g_out;
        logic [1:0] b_out;
        r_sum = {1'b0, a[7:5]} + {1'b0, b[7:5]};
        g_sum = {1'b0, a[4:2]} + {1'b0, b[4:2]};
        b_sum = {1'b0, a[1:0]} + {1'b0, b[1:0]};
        r_out = r_sum[3] ? 3'd7 : r_sum[2:0];
        g_out = g_sum[3] ? 3'd7 : g_sum[2:0];
        b_out = b_sum[2] ? 2'd3 : b_sum[1:0];
        return {r_out, g_out, b_out};
    endfunction
endpackage

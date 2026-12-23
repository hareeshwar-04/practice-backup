`timescale 1ns / 1ps

// LuxCore-RV32 On-Chip BRAM & MMIO Address Decoder / Bus Fabric
// - 32 KB Instruction BRAM @ 0x0000_0000 (with read-only data port for .rodata)
// - 16 KB Data BRAM @ 0x0001_0000 (byte-enable writes)
// - Top-nibble decode (REG_MEM/REG_VGA/REG_RAY/REG_IO), byte-lane extractor, read mux
module luxcore_mem_bus #(
    parameter string IMEM_FILE = "firmware.mem"
) (
    input  logic        clk,

    // CPU instruction fetch port
    input  logic [31:0] imem_addr,
    output logic [31:0] imem_rdata,

    // CPU data / MMIO bus
    input  logic        dmem_re,
    input  logic        dmem_we,
    input  logic [3:0]  dmem_wstrb,
    input  logic [31:0] dmem_addr,
    input  logic [31:0] dmem_wdata,
    output logic [31:0] dmem_rdata,
    output logic        dmem_is_sync_rd,

    // Byte lane extracted for 8-bit MMIO targets (FB / HUD / Material Grid)
    output logic [7:0]  wr_byte_lane,

    // Peripheral chip selects & read data
    output logic        sel_fb,
    output logic        sel_clut,
    output logic        sel_hud,
    output logic        sel_ray,
    output logic        sel_io,

    input  logic [7:0]  fb_rdata,
    input  logic [7:0]  hud_rdata,
    input  logic [31:0] ray_mmio_rdata,
    input  logic [31:0] io_rdata
);
    import luxcore_pkg::*;

    // Address region decode
    logic sel_imem_d, sel_dmem;
    always_comb begin
        sel_imem_d = (dmem_addr[31:28] == REG_MEM) && (dmem_addr[16] == 1'b0);
        sel_dmem   = (dmem_addr[31:28] == REG_MEM) && (dmem_addr[16] == 1'b1);
        sel_fb     = (dmem_addr[31:28] == REG_VGA) && (dmem_addr[19:17] == 3'b000); // 0x1000_0000..0x1001_FFFF
        sel_clut   = (dmem_addr[31:28] == REG_VGA) && (dmem_addr[19:16] == 4'h2);   // 0x1002_0000
        sel_hud    = (dmem_addr[31:28] == REG_VGA) && (dmem_addr[19:16] == 4'h3);   // 0x1003_0000
        sel_ray    = (dmem_addr[31:28] == REG_RAY);
        sel_io     = (dmem_addr[31:28] == REG_IO);
    end

    // 32 KB Instruction BRAM (8192 x 32-bit @ 0x0000_0000)
    (* rom_style = "block" *) logic [31:0] imem [0:8191];
    initial begin
        $readmemh(IMEM_FILE, imem);
    end

    logic [31:0] imem_d_rdata;
    always_ff @(posedge clk) begin
        imem_rdata   <= imem[imem_addr[14:2]];
        imem_d_rdata <= imem[dmem_addr[14:2]];
    end

    // 16 KB Data BRAM (4096 x 32-bit @ 0x0001_0000) with byte enables
    (* ram_style = "block" *) logic [31:0] dmem [0:4095];
    logic [31:0] dmem_q;
    always_ff @(posedge clk) begin
        if (dmem_we && sel_dmem) begin
            if (dmem_wstrb[0]) dmem[dmem_addr[13:2]][7:0]   <= dmem_wdata[7:0];
            if (dmem_wstrb[1]) dmem[dmem_addr[13:2]][15:8]  <= dmem_wdata[15:8];
            if (dmem_wstrb[2]) dmem[dmem_addr[13:2]][23:16] <= dmem_wdata[23:16];
            if (dmem_wstrb[3]) dmem[dmem_addr[13:2]][31:24] <= dmem_wdata[31:24];
        end
        dmem_q <= dmem[dmem_addr[13:2]];
    end

    // Byte lane selector for SB writes into byte-addressed MMIO blocks
    always_comb begin
        case (dmem_addr[1:0])
            2'b00:   wr_byte_lane = dmem_wdata[7:0];
            2'b01:   wr_byte_lane = dmem_wdata[15:8];
            2'b10:   wr_byte_lane = dmem_wdata[23:16];
            default: wr_byte_lane = dmem_wdata[31:24];
        endcase
    end

    // Synchronous-read indicator & read data mux
    assign dmem_is_sync_rd = sel_imem_d || sel_dmem || sel_fb || sel_hud;

    always_comb begin
        if (sel_imem_d)     dmem_rdata = imem_d_rdata;
        else if (sel_dmem)  dmem_rdata = dmem_q;
        else if (sel_fb)    dmem_rdata = {4{fb_rdata}};
        else if (sel_hud)   dmem_rdata = {4{hud_rdata}};
        else if (sel_ray)   dmem_rdata = ray_mmio_rdata;
        else if (sel_io)    dmem_rdata = io_rdata;
        else                dmem_rdata = 32'd0;
    end
endmodule

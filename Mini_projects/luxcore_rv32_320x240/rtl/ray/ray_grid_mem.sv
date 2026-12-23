`timescale 1ns / 1ps

// Ray Engine Material Grid & Configuration Registers (0x2000_xxxx)
// - 40x30 x 2-bit distributed RAM (1200 tiles, shift-add indexing, zero DSPs)
// - RAY_CFG @ 0x800: [7:0] = wall_penalty (default 40), [16:8] = max_steps (default 320)
// - 3 muxed read ports (shared between ST_IDLE/MMIO and ST_MARCH; CPU is stalled in ST_MARCH)
// - Replicates mat_grid byte reads across all 4 lanes so LB/LBU work at any addr[1:0]
module ray_grid_mem (
    input  logic        clk,
    input  logic        rst,

    // MMIO interface (0x2000_xxxx)
    input  logic        mmio_we,
    input  logic [11:0] mmio_addr,
    input  logic [31:0] mmio_wdata,
    output logic [31:0] mmio_rdata,

    // Config outputs to ray engine
    output logic [7:0]  wall_penalty,
    output logic [8:0]  max_steps,

    // Read-port mode select (0 = ST_IDLE / MMIO, 1 = ST_MARCH)
    input  logic        in_march,

    // Tile coordinate read inputs (tx: 0..39, ty: 0..29)
    input  logic [5:0]  start_tx,
    input  logic [4:0]  start_ty,
    input  logic [5:0]  end_tx,
    input  logic [4:0]  end_ty,
    input  logic [5:0]  cur_tx,
    input  logic [4:0]  cur_ty,
    input  logic [5:0]  nxt_tx,
    input  logic [4:0]  nxt_ty,

    output logic [1:0]  start_mat,
    output logic [1:0]  end_mat,
    output logic [1:0]  mat_adj_x,
    output logic [1:0]  mat_adj_y,
    output logic [1:0]  mat_nxt
);
    import luxcore_pkg::*;

    localparam logic [11:0] RAY_CFG_OFF   = 12'h800;
    localparam logic [7:0]  DEF_PENALTY   = 8'd40;
    localparam logic [8:0]  DEF_MAX_STEPS = 9'd320;
    localparam logic [5:0]  GRID_W_MAX    = 6'(GRID_W);
    localparam logic [4:0]  GRID_H_MAX    = 5'(GRID_H);

    // Shift-add index helper: y * 40 + x = (y << 5) + (y << 3) + x
    function automatic logic [10:0] tile_idx(input logic [5:0] tx, input logic [4:0] ty);
        logic [5:0]  cx;
        logic [4:0]  cy;
        logic [10:0] y40;
        cx  = (tx < GRID_W_MAX) ? tx : 6'd0;
        cy  = (ty < GRID_H_MAX) ? ty : 5'd0;
        y40 = ({6'b0, cy} << 5) + ({6'b0, cy} << 3);
        return y40 + {5'b0, cx};
    endfunction

    // RAY_CFG register
    always_ff @(posedge clk) begin
        if (rst) begin
            wall_penalty <= DEF_PENALTY;
            max_steps    <= DEF_MAX_STEPS;
        end else if (mmio_we && mmio_addr == RAY_CFG_OFF) begin
            wall_penalty <= mmio_wdata[7:0];
            max_steps    <= mmio_wdata[16:8];
        end
    end

    // 40x30 x 2-bit material grid
    (* ram_style = "distributed" *) logic [1:0] mat_grid [0:GRID_SZ-1];

    always_ff @(posedge clk) begin
        if (mmio_we && mmio_addr < 12'(GRID_SZ)) begin
            mat_grid[mmio_addr[10:0]] <= mmio_wdata[1:0];
        end
    end

    // 3 shared combinational read ports (halves LUT-RAM replication vs 6 ports)
    logic [10:0] p0_addr, p1_addr, p2_addr;
    logic [1:0]  p0_mat,  p1_mat,  p2_mat;
    logic [10:0] mmio_idx_safe;

    always_comb begin
        mmio_idx_safe = (mmio_addr < 12'(GRID_SZ)) ? mmio_addr[10:0] : 11'd0;

        p0_addr = in_march ? tile_idx(nxt_tx, cur_ty) : tile_idx(start_tx, start_ty);
        p1_addr = in_march ? tile_idx(cur_tx, nxt_ty) : tile_idx(end_tx,   end_ty);
        p2_addr = in_march ? tile_idx(nxt_tx, nxt_ty) : mmio_idx_safe;

        p0_mat = mat_grid[p0_addr];
        p1_mat = mat_grid[p1_addr];
        p2_mat = mat_grid[p2_addr];

        start_mat = p0_mat;
        mat_adj_x = p0_mat;
        end_mat   = p1_mat;
        mat_adj_y = p1_mat;
        mat_nxt   = p2_mat;

        // Replicate byte across all 4 lanes so LB/LBU work at any byte offset
        if (mmio_addr == RAY_CFG_OFF)
            mmio_rdata = {15'b0, max_steps, wall_penalty};
        else if (mmio_addr < 12'(GRID_SZ))
            mmio_rdata = {4{6'b0, p2_mat}};
        else
            mmio_rdata = 32'd0;
    end
endmodule

`timescale 1ns / 1ps

// LuxCore-RV32 Ray Traversal & Color Blending Coprocessor
// - 40x30 x 2-bit material grid (single-cycle multi-read distributed RAM)
// - 1024 x 8-bit 1/d^2 falloff LUT (ROM)
// - Supercover integer Bresenham/DDA engine for RAY.ATTEN and RAY.DIST
// - 1-cycle combinational RGB.ADD (RGB332 saturating add)
module ray_engine #(
    parameter string LUT_FILE = "inv_d2_lut.mem"
) (
    input  logic        clk,
    input  logic        rst,

    // MMIO grid & config interface (0x2000_xxxx)
    input  logic        mmio_we,
    input  logic [11:0] mmio_addr,    // byte offset within 0x2000_0000
    input  logic [31:0] mmio_wdata,
    output logic [31:0] mmio_rdata,

    // Coprocessor instruction handshake
    input  logic        ray_valid,    // high while CPU requests RAY.ATTEN or RAY.DIST
    input  logic [2:0]  ray_funct3,   // 000=RAY.ATTEN, 001=RAY.DIST, 010=RGB.ADD
    input  logic [31:0] ray_rs1,
    input  logic [31:0] ray_rs2,
    output logic        ray_ready,    // pulses high for 1 cycle when result valid
    output logic [31:0] ray_result
);
    import luxcore_pkg::*;

    // -------------------------------------------------------------------------
    // Configuration register RAY_CFG @ 0x2000_0800
    // [7:0]  = WALL_PENALTY (default 40)
    // [15:8] = MAX_STEPS    (default 160)
    // -------------------------------------------------------------------------
    logic [7:0] wall_penalty;
    logic [7:0] max_steps;

    always_ff @(posedge clk) begin
        if (rst) begin
            wall_penalty <= 8'd40;
            max_steps    <= 8'd160;
        end else if (mmio_we && mmio_addr == 12'h800) begin
            wall_penalty <= mmio_wdata[7:0];
            max_steps    <= mmio_wdata[15:8];
        end
    end

    // -------------------------------------------------------------------------
    // 40x30 x 2-bit Material Grid (1200 entries = 2400 bits)
    // Uses shift-add indexing: y*40 + x = (y << 5) + (y << 3) + x (zero DSPs!)
    // -------------------------------------------------------------------------
    (* ram_style = "distributed" *) logic [1:0] mat_grid [0:GRID_SZ-1];

    always_ff @(posedge clk) begin
        if (mmio_we && mmio_addr < 12'(GRID_SZ)) begin
            mat_grid[mmio_addr[10:0]] <= mmio_wdata[1:0];
        end
    end

    // Combinational read helper for tile coords (tx in 0..39, ty in 0..29)
    function automatic logic [10:0] tile_idx(input logic [5:0] tx, input logic [4:0] ty);
        logic [10:0] y40;
        y40 = ({6'b0, ty} << 5) + ({6'b0, ty} << 3);
        return y40 + {5'b0, tx};
    endfunction

    // MMIO read (zero-latency for grid & cfg)
    always_comb begin
        if (mmio_addr == 12'h800) begin
            mmio_rdata = {16'b0, max_steps, wall_penalty};
        end else if (mmio_addr < 12'(GRID_SZ)) begin
            mmio_rdata = {30'b0, mat_grid[mmio_addr[10:0]]};
        end else begin
            mmio_rdata = 32'b0;
        end
    end

    // -------------------------------------------------------------------------
    // 1024 x 8-bit INV_D2_LUT (initialized from inv_d2_lut.mem)
    // -------------------------------------------------------------------------
    (* rom_style = "block" *) logic [7:0] inv_d2_lut [0:1023];
    initial begin
        $readmemh(LUT_FILE, inv_d2_lut);
    end

    logic [9:0] lut_addr;
    logic [7:0] lut_rdata;
    always_ff @(posedge clk) begin
        lut_rdata <= inv_d2_lut[lut_addr];
    end

    // -------------------------------------------------------------------------
    // Supercover DDA FSM
    // -------------------------------------------------------------------------
    typedef enum logic [1:0] {
        ST_IDLE   = 2'd0,
        ST_MARCH  = 2'd1,
        ST_LUT    = 2'd2,
        ST_DONE   = 2'd3
    } state_t;

    state_t state;
    logic   mode_dist; // 0 = RAY.ATTEN, 1 = RAY.DIST

    // Current integer coords (pixel space 0..159, 0..119 for DIST; tile space 0..39, 0..29 for ATTEN)
    logic signed [9:0] cur_x, cur_y;
    logic signed [9:0] end_x, end_y;
    logic signed [9:0] d_abs_x, d_abs_y;
    logic signed [1:0] step_sx, step_sy;
    logic signed [11:0] err;

    // Saved pixel-space endpoints for ATTEN d_sq calculation
    logic [7:0] orig_x1, orig_y1, orig_x2, orig_y2;

    // Accumulators / result regs
    logic [15:0] penalty_acc;
    logic [13:0] step_cnt;
    logic [31:0] result_q;

    // Precomputed combinational step signals
    logic signed [12:0] e2;
    logic do_sx, do_sy;
    logic signed [9:0] nxt_x, nxt_y;
    logic signed [11:0] nxt_err;
    logic nxt_oob;

    // Tile coords for supercover checks
    logic [5:0] chk_tx_n, chk_tx_c;
    logic [4:0] chk_ty_n, chk_ty_c;
    logic [1:0] mat_adj_x, mat_adj_y, mat_nxt;
    logic [1:0] start_mat, end_mat;

    // Distance squared datapath (registered before LUT read: at most 2 DSP48E1)
    logic signed [8:0]  px_dx, px_dy;
    logic [17:0]        px_dx2, px_dy2;
    logic [18:0]        d_sq;
    logic [14:0]        d_sq_sh;

    always_comb begin
        // Next step calculation (Bresenham supercover)
        e2    = {err[11], err} <<< 1;
        do_sx = (e2 > -$signed({3'b0, d_abs_y}));
        do_sy = (e2 <  $signed({3'b0, d_abs_x}));
        nxt_x = do_sx ? (cur_x + $signed({{8{step_sx[1]}}, step_sx})) : cur_x;
        nxt_y = do_sy ? (cur_y + $signed({{8{step_sy[1]}}, step_sy})) : cur_y;
        nxt_err = err
                + (do_sx ? -$signed({2'b0, d_abs_y}) : 12'sd0)
                + (do_sy ?  $signed({2'b0, d_abs_x}) : 12'sd0);

        // Pixel-space supercover DDA for BOTH RAY.ATTEN and RAY.DIST!
        // Gives razor-sharp 1-pixel diagonal shadow edges (no 4x4 tile blockiness).
        // WALL_PENALTY is charged once per distinct drywall tile crossed via last_pen_tile.
        nxt_oob  = (nxt_x < 10'sd0) || (nxt_x >= 10'sd160) ||
                   (nxt_y < 10'sd0) || (nxt_y >= 10'sd120);
        chk_tx_c = (cur_x[7:2] < 6'd40) ? cur_x[7:2] : 6'd0;
        chk_ty_c = (cur_y[6:2] < 5'd30) ? cur_y[6:2] : 5'd0;
        chk_tx_n = (nxt_x[7:2] < 6'd40) ? nxt_x[7:2] : 6'd0;
        chk_ty_n = (nxt_y[6:2] < 5'd30) ? nxt_y[6:2] : 5'd0;

        mat_adj_x = mat_grid[tile_idx(chk_tx_n, chk_ty_c)];
        mat_adj_y = mat_grid[tile_idx(chk_tx_c, chk_ty_n)];
        mat_nxt   = mat_grid[tile_idx(chk_tx_n, chk_ty_n)];

        // Start/end tiles from incoming rs1/rs2 (used on ST_IDLE launch)
        start_mat = mat_grid[tile_idx(
            (ray_rs1[7:2]  < 6'd40) ? ray_rs1[7:2]  : 6'd0,
            (ray_rs1[14:10]< 5'd30) ? ray_rs1[14:10]: 5'd0
        )];
        end_mat   = mat_grid[tile_idx(
            (ray_rs2[7:2]  < 6'd40) ? ray_rs2[7:2]  : 6'd0,
            (ray_rs2[14:10]< 5'd30) ? ray_rs2[14:10]: 5'd0
        )];

        // Distance squared (pixel space) -> LUT index min(d_sq >> 4, 1023)
        px_dx   = $signed({1'b0, orig_x2}) - $signed({1'b0, orig_x1});
        px_dy   = $signed({1'b0, orig_y2}) - $signed({1'b0, orig_y1});
        px_dx2  = px_dx * px_dx;
        px_dy2  = px_dy * px_dy;
        d_sq    = {1'b0, px_dx2} + {1'b0, px_dy2};
        d_sq_sh = d_sq[18:4];
        lut_addr = (d_sq_sh > 15'd1023) ? 10'd1023 : d_sq_sh[9:0];
    end

    // Launch helper temporaries
    logic signed [7:0]  dir_dx_s, dir_dy_s;
    logic [7:0]         in_x1, in_y1, in_x2, in_y2;
    logic signed [9:0]  px1_s, py1_s, px2_s, py2_s;
    logic signed [9:0]  diff_x, diff_y;
    logic [15:0]        step_pen;
    logic               diag_opaque;
    logic               in_start_oob, in_end_oob;

    always_comb begin
        in_x1    = ray_rs1[7:0];
        in_y1    = ray_rs1[15:8];
        in_x2    = ray_rs2[7:0];
        in_y2    = ray_rs2[15:8];
        dir_dx_s = $signed(ray_rs2[7:0]);
        dir_dy_s = $signed(ray_rs2[15:8]);

        px1_s  = {2'b0, in_x1};
        py1_s  = {2'b0, in_y1};
        px2_s  = {2'b0, in_x2};
        py2_s  = {2'b0, in_y2};
        diff_x = px2_s - px1_s;
        diff_y = py2_s - py1_s;

        in_start_oob = (in_x1 >= 8'd160) || (in_y1 >= 8'd120);
        in_end_oob   = (in_x2 >= 8'd160) || (in_y2 >= 8'd120);

        diag_opaque  = do_sx && do_sy &&
                       ((mat_adj_x == MAT_CONCRETE) || (mat_adj_x == MAT_MIRROR) ||
                        (mat_adj_y == MAT_CONCRETE) || (mat_adj_y == MAT_MIRROR));

        // Per-pixel drywall attenuation: WALL_PENALTY >> 2 on every DDA step in drywall!
        // Perpendicular 4-px crossing = 1x WALL_PENALTY; oblique angles scale smoothly with zero seam stripes.
        if (mat_nxt == MAT_DRYWALL) step_pen = {10'b0, wall_penalty[7:2]};
        else                        step_pen = 16'd0;
    end

    // Sequential FSM
    always_ff @(posedge clk) begin
        if (rst) begin
            state       <= ST_IDLE;
            mode_dist   <= 1'b0;
            cur_x       <= '0;
            cur_y       <= '0;
            end_x       <= '0;
            end_y       <= '0;
            d_abs_x     <= '0;
            d_abs_y     <= '0;
            step_sx     <= '0;
            step_sy     <= '0;
            err         <= '0;
            orig_x1     <= '0;
            orig_y1     <= '0;
            orig_x2     <= '0;
            orig_y2     <= '0;
            penalty_acc   <= '0;
            step_cnt      <= '0;
            result_q    <= '0;
        end else begin
            case (state)
                ST_IDLE: begin
                    if (ray_valid && (ray_funct3 == F3_RAY_ATTEN || ray_funct3 == F3_RAY_DIST)) begin
                        orig_x1     <= in_x1;
                        orig_y1     <= in_y1;
                        orig_x2     <= in_x2;
                        orig_y2     <= in_y2;
                        penalty_acc   <= 16'd0;
                        step_cnt      <= 14'd0;

                        if (ray_funct3 == F3_RAY_ATTEN) begin
                            mode_dist <= 1'b0;
                            // Reject out-of-bounds or solid start/end immediately
                            if (in_start_oob || in_end_oob ||
                                start_mat[1] == 1'b1 || end_mat[1] == 1'b1) begin
                                result_q <= 32'd0;
                                state    <= ST_DONE;
                            end else if (px1_s == px2_s && py1_s == py2_s) begin
                                state <= ST_LUT;
                            end else begin
                                cur_x   <= px1_s;
                                cur_y   <= py1_s;
                                end_x   <= px2_s;
                                end_y   <= py2_s;
                                d_abs_x <= (diff_x >= 0) ? diff_x : -diff_x;
                                d_abs_y <= (diff_y >= 0) ? diff_y : -diff_y;
                                step_sx <= (diff_x >= 0) ? 2'sd1 : -2'sd1;
                                step_sy <= (diff_y >= 0) ? 2'sd1 : -2'sd1;
                                err     <= $signed({2'b0, (diff_x >= 0) ? diff_x : -diff_x})
                                         - $signed({2'b0, (diff_y >= 0) ? diff_y : -diff_y});
                                state   <= ST_MARCH;
                            end
                        end else begin
                            // RAY.DIST (160x120 pixel space supercover DDA)
                            mode_dist <= 1'b1;
                            if (in_start_oob) begin
                                result_q <= 32'd0;
                                state    <= ST_DONE;
                            end else if (start_mat != MAT_AIR) begin
                                result_q <= {16'b0, start_mat, 14'd0};
                                state    <= ST_DONE;
                            end else if (dir_dx_s == 8'sd0 && dir_dy_s == 8'sd0) begin
                                result_q <= {16'b0, MAT_AIR, 14'd0};
                                state    <= ST_DONE;
                            end else begin
                                cur_x   <= {2'b0, in_x1};
                                cur_y   <= {2'b0, in_y1};
                                d_abs_x <= dir_dx_s[7] ? (-$signed({{2{dir_dx_s[7]}}, dir_dx_s})) : $signed({{2{dir_dx_s[7]}}, dir_dx_s});
                                d_abs_y <= dir_dy_s[7] ? (-$signed({{2{dir_dy_s[7]}}, dir_dy_s})) : $signed({{2{dir_dy_s[7]}}, dir_dy_s});
                                step_sx <= dir_dx_s[7] ? -2'sd1 : 2'sd1;
                                step_sy <= dir_dy_s[7] ? -2'sd1 : 2'sd1;
                                err     <= $signed({2'b0, dir_dx_s[7] ? (-$signed({{2{dir_dx_s[7]}}, dir_dx_s})) : $signed({{2{dir_dx_s[7]}}, dir_dx_s})})
                                         - $signed({2'b0, dir_dy_s[7] ? (-$signed({{2{dir_dy_s[7]}}, dir_dy_s})) : $signed({{2{dir_dy_s[7]}}, dir_dy_s})});
                                state   <= ST_MARCH;
                            end
                        end
                    end
                end

                ST_MARCH: begin
                    if (!mode_dist) begin
                        // RAY.ATTEN step in 40x30 tile grid
                        if (nxt_oob) begin
                            result_q <= 32'd0;
                            state    <= ST_DONE;
                        end else if (diag_opaque || mat_nxt[1] == 1'b1) begin
                            // Hit concrete (10) or mirror (11) -> return 0 immediately
                            result_q <= 32'd0;
                            state    <= ST_DONE;
                        end else begin
                            penalty_acc   <= penalty_acc + step_pen;
                            cur_x         <= nxt_x;
                            cur_y         <= nxt_y;
                            err           <= nxt_err;
                            if (nxt_x == end_x && nxt_y == end_y) begin
                                state <= ST_LUT;
                            end
                        end
                    end else begin
                        // RAY.DIST step in 160x120 pixel grid
                        if (step_cnt >= {6'b0, max_steps}) begin
                            result_q <= {16'b0, MAT_AIR, step_cnt};
                            state    <= ST_DONE;
                        end else if (nxt_oob) begin
                            result_q <= {16'b0, MAT_AIR, step_cnt + 14'd1};
                            state    <= ST_DONE;
                        end else if (do_sx && do_sy && (mat_adj_x != MAT_AIR)) begin
                            // rd[16] = hit_axis (0 = vertical X-boundary crossed -> reflect dx)
                            result_q <= {15'b0, 1'b0, mat_adj_x, step_cnt + 14'd1};
                            state    <= ST_DONE;
                        end else if (do_sx && do_sy && (mat_adj_y != MAT_AIR)) begin
                            // rd[16] = hit_axis (1 = horizontal Y-boundary crossed -> reflect dy)
                            result_q <= {15'b0, 1'b1, mat_adj_y, step_cnt + 14'd1};
                            state    <= ST_DONE;
                        end else if (mat_nxt != MAT_AIR) begin
                            // Infer hit axis from which step moved (prefer X-face on exact tie)
                            result_q <= {15'b0, (do_sy && !do_sx), mat_nxt, step_cnt + 14'd1};
                            state    <= ST_DONE;
                        end else begin
                            cur_x    <= nxt_x;
                            cur_y    <= nxt_y;
                            err      <= nxt_err;
                            step_cnt <= step_cnt + 14'd1;
                        end
                    end
                end

                ST_LUT: begin
                    // lut_rdata will be valid on next edge; latch in ST_DONE transition
                    state <= ST_DONE;
                end

                ST_DONE: begin
                    state <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

    // Track whether ST_DONE came from ST_LUT so we subtract penalty cleanly
    logic from_lut;
    always_ff @(posedge clk) begin
        if (rst) from_lut <= 1'b0;
        else     from_lut <= (state == ST_LUT);
    end

    // Output mux: RGB.ADD is 1-cycle combinational; RAY.* completes in ST_DONE
    logic [7:0] atten_final;
    always_comb begin
        if ({8'b0, lut_rdata} > penalty_acc)
            atten_final = lut_rdata - penalty_acc[7:0];
        else
            atten_final = 8'd0;

        if (ray_valid && ray_funct3 == F3_RGB_ADD) begin
            ray_ready  = 1'b1;
            ray_result = {24'b0, rgb332_sat_add(ray_rs1[7:0], ray_rs2[7:0])};
        end else if (state == ST_DONE) begin
            ray_ready  = 1'b1;
            ray_result = from_lut ? {24'b0, atten_final} : result_q;
        end else begin
            ray_ready  = 1'b0;
            ray_result = 32'b0;
        end
    end
endmodule

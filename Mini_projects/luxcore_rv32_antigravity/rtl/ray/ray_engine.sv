`timescale 1ns / 1ps

// LuxCore-RV32 Ray Traversal & Color Blending Coprocessor (top wrapper)
// - Instantiates ray_grid_mem, dda_stepper, and atten_calc
// - Executes pixel-space supercover DDA for both RAY.ATTEN and RAY.DIST
// - Per-pixel drywall attenuation: penalty += (wall_penalty >> 2) per step
// - RAY.DIST returns {15'b0, hit_axis, hit_type[1:0], step_cnt[13:0]}
// - RGB.ADD executes in 1 combinational cycle via luxcore_pkg::rgb332_sat_add
module ray_engine #(
    parameter string LUT_FILE = "inv_d2_lut.mem"
) (
    input  logic        clk,
    input  logic        rst,

    // MMIO grid & config interface (0x2000_xxxx)
    input  logic        mmio_we,
    input  logic [11:0] mmio_addr,
    input  logic [31:0] mmio_wdata,
    output logic [31:0] mmio_rdata,

    // Coprocessor instruction handshake
    input  logic        ray_valid,
    input  logic [2:0]  ray_funct3,
    input  logic [31:0] ray_rs1,
    input  logic [31:0] ray_rs2,
    output logic        ray_ready,
    output logic [31:0] ray_result
);
    import luxcore_pkg::*;

    typedef enum logic [1:0] {
        ST_IDLE  = 2'd0,
        ST_MARCH = 2'd1,
        ST_LUT   = 2'd2,
        ST_DONE  = 2'd3
    } state_t;

    state_t state;
    logic   mode_dist; // 0 = RAY.ATTEN, 1 = RAY.DIST
    logic   from_lut;

    // March state registers (160x120 pixel space)
    logic signed [9:0]  cur_x, cur_y;
    logic signed [9:0]  end_x, end_y;
    logic signed [9:0]  d_abs_x, d_abs_y;
    logic signed [1:0]  step_sx, step_sy;
    logic signed [11:0] err;

    // Saved endpoints for atten_calc distance-squared lookup
    logic [7:0]  orig_x1, orig_y1, orig_x2, orig_y2;
    logic [15:0] penalty_acc;
    logic [13:0] step_cnt;
    logic [31:0] result_q;

    // Wires to sub-modules
    logic [7:0] wall_penalty, max_steps;
    logic [1:0] start_mat, end_mat;
    logic [1:0] mat_adj_x, mat_adj_y, mat_nxt;
    logic       do_sx, do_sy, nxt_oob;
    logic signed [9:0]  nxt_x, nxt_y;
    logic signed [11:0] nxt_err;
    logic [7:0] atten_final;

    // Sub-module 1: material grid & config registers
    ray_grid_mem u_grid (
        .clk          (clk),
        .rst          (rst),
        .mmio_we      (mmio_we),
        .mmio_addr    (mmio_addr),
        .mmio_wdata   (mmio_wdata),
        .mmio_rdata   (mmio_rdata),
        .wall_penalty (wall_penalty),
        .max_steps    (max_steps),
        .in_march     (state == ST_MARCH),
        .start_tx     (ray_rs1[7:2]),
        .start_ty     (ray_rs1[14:10]),
        .end_tx       (ray_rs2[7:2]),
        .end_ty       (ray_rs2[14:10]),
        .cur_tx       (cur_x[7:2]),
        .cur_ty       (cur_y[6:2]),
        .nxt_tx       (nxt_x[7:2]),
        .nxt_ty       (nxt_y[6:2]),
        .start_mat    (start_mat),
        .end_mat      (end_mat),
        .mat_adj_x    (mat_adj_x),
        .mat_adj_y    (mat_adj_y),
        .mat_nxt      (mat_nxt)
    );

    // Sub-module 2: combinational supercover DDA stepper
    dda_stepper u_dda (
        .cur_x   (cur_x),
        .cur_y   (cur_y),
        .d_abs_x (d_abs_x),
        .d_abs_y (d_abs_y),
        .step_sx (step_sx),
        .step_sy (step_sy),
        .err     (err),
        .do_sx   (do_sx),
        .do_sy   (do_sy),
        .nxt_x   (nxt_x),
        .nxt_y   (nxt_y),
        .nxt_err (nxt_err),
        .nxt_oob (nxt_oob)
    );

    // Sub-module 3: d^2 falloff LUT & saturating penalty subtraction
    atten_calc #(.LUT_FILE(LUT_FILE)) u_atten (
        .clk         (clk),
        .x1          (orig_x1),
        .y1          (orig_y1),
        .x2          (orig_x2),
        .y2          (orig_y2),
        .penalty_acc (penalty_acc),
        .atten_out   (atten_final)
    );

    // Clean combinational launch & step helpers
    logic [7:0]        in_x1, in_y1, in_x2, in_y2;
    logic signed [7:0] dir_dx_s, dir_dy_s;
    logic signed [9:0] dir_dx_ext, dir_dy_ext;
    logic signed [9:0] abs_dir_x, abs_dir_y;
    logic signed [9:0] px1_s, py1_s, px2_s, py2_s;
    logic signed [9:0] diff_x, diff_y;
    logic signed [9:0] abs_diff_x, abs_diff_y;
    logic signed [11:0] atten_init_err, dist_init_err;
    logic              in_start_oob, in_end_oob;
    logic              diag_opaque;
    logic [15:0]       step_pen;
    logic              hit_axis_cardinal;

    always_comb begin
        in_x1 = ray_rs1[7:0];
        in_y1 = ray_rs1[15:8];
        in_x2 = ray_rs2[7:0];
        in_y2 = ray_rs2[15:8];

        in_start_oob = (in_x1 >= 8'(FB_W)) || (in_y1 >= 8'(FB_H));
        in_end_oob   = (in_x2 >= 8'(FB_W)) || (in_y2 >= 8'(FB_H));

        // RAY.ATTEN endpoint deltas
        px1_s      = {2'b0, in_x1};
        py1_s      = {2'b0, in_y1};
        px2_s      = {2'b0, in_x2};
        py2_s      = {2'b0, in_y2};
        diff_x     = px2_s - px1_s;
        diff_y     = py2_s - py1_s;
        abs_diff_x = (diff_x >= 10'sd0) ? diff_x : -diff_x;
        abs_diff_y = (diff_y >= 10'sd0) ? diff_y : -diff_y;
        atten_init_err = $signed({2'b0, abs_diff_x}) - $signed({2'b0, abs_diff_y});

        // RAY.DIST signed 8-bit direction deltas (safe for -128)
        dir_dx_s   = $signed(ray_rs2[7:0]);
        dir_dy_s   = $signed(ray_rs2[15:8]);
        dir_dx_ext = {{2{dir_dx_s[7]}}, dir_dx_s};
        dir_dy_ext = {{2{dir_dy_s[7]}}, dir_dy_s};
        abs_dir_x  = dir_dx_s[7] ? -dir_dx_ext : dir_dx_ext;
        abs_dir_y  = dir_dy_s[7] ? -dir_dy_ext : dir_dy_ext;
        dist_init_err = $signed({2'b0, abs_dir_x}) - $signed({2'b0, abs_dir_y});

        // Supercover corner block for opaque tiles (concrete or mirror)
        diag_opaque = do_sx && do_sy &&
                      ((mat_adj_x == MAT_CONCRETE) || (mat_adj_x == MAT_MIRROR) ||
                       (mat_adj_y == MAT_CONCRETE) || (mat_adj_y == MAT_MIRROR));

        // Per-pixel drywall attenuation (1/4 wall_penalty per pixel step; explicit if/else avoids X)
        if (mat_nxt == MAT_DRYWALL) step_pen = {10'b0, wall_penalty[7:2]};
        else                        step_pen = 16'd0;

        hit_axis_cardinal = do_sy && !do_sx;
    end

    // Sequential 4-state FSM
    always_ff @(posedge clk) begin
        if (rst) begin
            state       <= ST_IDLE;
            mode_dist   <= 1'b0;
            from_lut    <= 1'b0;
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
            penalty_acc <= '0;
            step_cnt    <= '0;
            result_q    <= '0;
        end else begin
            from_lut <= (state == ST_LUT);

            case (state)
                ST_IDLE: begin
                    if (ray_valid && (ray_funct3 == F3_RAY_ATTEN || ray_funct3 == F3_RAY_DIST)) begin
                        orig_x1     <= in_x1;
                        orig_y1     <= in_y1;
                        orig_x2     <= in_x2;
                        orig_y2     <= in_y2;
                        penalty_acc <= 16'd0;
                        step_cnt    <= 14'd0;

                        if (ray_funct3 == F3_RAY_ATTEN) begin
                            mode_dist <= 1'b0;
                            if (in_start_oob || in_end_oob || start_mat[1] || end_mat[1]) begin
                                result_q <= 32'd0;
                                state    <= ST_DONE;
                            end else if (px1_s == px2_s && py1_s == py2_s) begin
                                state <= ST_LUT;
                            end else begin
                                cur_x   <= px1_s;
                                cur_y   <= py1_s;
                                end_x   <= px2_s;
                                end_y   <= py2_s;
                                d_abs_x <= abs_diff_x;
                                d_abs_y <= abs_diff_y;
                                step_sx <= (diff_x >= 10'sd0) ? 2'sd1 : -2'sd1;
                                step_sy <= (diff_y >= 10'sd0) ? 2'sd1 : -2'sd1;
                                err     <= atten_init_err;
                                state   <= ST_MARCH;
                            end
                        end else begin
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
                                cur_x   <= px1_s;
                                cur_y   <= py1_s;
                                d_abs_x <= abs_dir_x;
                                d_abs_y <= abs_dir_y;
                                step_sx <= dir_dx_s[7] ? -2'sd1 : 2'sd1;
                                step_sy <= dir_dy_s[7] ? -2'sd1 : 2'sd1;
                                err     <= dist_init_err;
                                state   <= ST_MARCH;
                            end
                        end
                    end
                end

                ST_MARCH: begin
                    if (!mode_dist) begin
                        // RAY.ATTEN march in 160x120 pixel space
                        if (nxt_oob || diag_opaque || mat_nxt[1]) begin
                            result_q <= 32'd0;
                            state    <= ST_DONE;
                        end else begin
                            penalty_acc <= penalty_acc + step_pen;
                            cur_x       <= nxt_x;
                            cur_y       <= nxt_y;
                            err         <= nxt_err;
                            if (nxt_x == end_x && nxt_y == end_y) begin
                                state <= ST_LUT;
                            end
                        end
                    end else begin
                        // RAY.DIST march in 160x120 pixel space (rd[16] = hit_axis)
                        if (step_cnt >= {6'b0, max_steps}) begin
                            result_q <= {16'b0, MAT_AIR, step_cnt};
                            state    <= ST_DONE;
                        end else if (nxt_oob) begin
                            result_q <= {16'b0, MAT_AIR, step_cnt + 14'd1};
                            state    <= ST_DONE;
                        end else if (do_sx && do_sy && (mat_adj_x != MAT_AIR)) begin
                            result_q <= {15'b0, 1'b0, mat_adj_x, step_cnt + 14'd1};
                            state    <= ST_DONE;
                        end else if (do_sx && do_sy && (mat_adj_y != MAT_AIR)) begin
                            result_q <= {15'b0, 1'b1, mat_adj_y, step_cnt + 14'd1};
                            state    <= ST_DONE;
                        end else if (mat_nxt != MAT_AIR) begin
                            result_q <= {15'b0, hit_axis_cardinal, mat_nxt, step_cnt + 14'd1};
                            state    <= ST_DONE;
                        end else begin
                            cur_x    <= nxt_x;
                            cur_y    <= nxt_y;
                            err      <= nxt_err;
                            step_cnt <= step_cnt + 14'd1;
                        end
                    end
                end

                ST_LUT:  state <= ST_DONE;
                ST_DONE: state <= ST_IDLE;
                default: state <= ST_IDLE;
            endcase
        end
    end

    // Output mux: RGB.ADD is 1-cycle combinational; RAY.* completes in ST_DONE
    always_comb begin
        if (ray_valid && ray_funct3 == F3_RGB_ADD) begin
            ray_ready  = 1'b1;
            ray_result = {24'b0, rgb332_sat_add(ray_rs1[7:0], ray_rs2[7:0])};
        end else if (state == ST_DONE) begin
            ray_ready  = 1'b1;
            ray_result = from_lut ? {24'b0, atten_final} : result_q;
        end else begin
            ray_ready  = 1'b0;
            ray_result = 32'd0;
        end
    end
endmodule

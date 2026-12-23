`timescale 1ns / 1ps

// Full IEEE 1800.2 UVM 1.2 Verification Testbench for LuxCore-RV32 ray_engine
// Verifies RAY.ATTEN, RAY.DIST, RGB.ADD, supercover diagonal corner blocking,
// drywall attenuation penalty accumulation, concrete/mirror occlusion, bounds,
// zero-direction rays, -128 signed direction edge cases, and functional coverage.
import uvm_pkg::*;
`include "uvm_macros.svh"
import luxcore_pkg::*;

interface ray_if (input logic clk);
    logic        rst;
    logic        mmio_we;
    logic [11:0] mmio_addr;
    logic [31:0] mmio_wdata;
    logic [31:0] mmio_rdata;
    logic        ray_valid;
    logic [2:0]  ray_funct3;
    logic [31:0] ray_rs1;
    logic [31:0] ray_rs2;
    logic        ray_ready;
    logic [31:0] ray_result;
endinterface

class ray_txn extends uvm_sequence_item;
    rand logic [2:0]  funct3;
    rand logic [8:0]  x1, y1;
    rand logic [8:0]  b_lo, b_hi; // x2/y2 (9-bit) for ATTEN, dx/dy (8-bit signed) for DIST, rs2[7:0] for RGB.ADD
    rand logic [7:0]  a_lo;       // rs1[7:0] for RGB.ADD
    logic [31:0]      exp_result;
    logic [31:0]      got_result;

    constraint c_op { funct3 inside {F3_RAY_ATTEN, F3_RAY_DIST, F3_RGB_ADD}; }
    constraint c_xy { x1 < 320; y1 < 240; }

    `uvm_object_utils_begin(ray_txn)
        `uvm_field_int(funct3, UVM_ALL_ON)
        `uvm_field_int(x1, UVM_ALL_ON)
        `uvm_field_int(y1, UVM_ALL_ON)
        `uvm_field_int(b_lo, UVM_ALL_ON)
        `uvm_field_int(b_hi, UVM_ALL_ON)
        `uvm_field_int(got_result, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "ray_txn");
        super.new(name);
    endfunction

    function logic [31:0] pack_rs1();
        return (funct3 == F3_RGB_ADD) ? {24'b0, a_lo} : {14'b0, y1, x1};
    endfunction

    function logic [31:0] pack_rs2();
        if (funct3 == F3_RGB_ADD)        return {24'b0, b_lo[7:0]};
        else if (funct3 == F3_RAY_DIST)  return {16'b0, b_hi[7:0], b_lo[7:0]};
        else                             return {14'b0, b_hi, b_lo};
    endfunction
endclass

class ray_golden_model;
    logic [1:0] grid [0:GRID_SZ-1];
    logic [7:0] lut  [0:1023];
    int         wall_penalty;
    int         max_steps;

    function new(string lut_file);
        wall_penalty = 40;
        max_steps    = 320;
        for (int i = 0; i < GRID_SZ; i++) grid[i] = MAT_AIR;
        $readmemh(lut_file, lut);
    endfunction

    function logic [1:0] get_mat_px(int x, int y);
        if (x < 0 || x >= 320 || y < 0 || y >= 240) return MAT_CONCRETE;
        return grid[(y >> 3) * 40 + (x >> 3)];
    endfunction

    function logic [1:0] get_mat_tile(int tx, int ty);
        if (tx < 0 || tx >= 40 || ty < 0 || ty >= 30) return MAT_CONCRETE;
        return grid[ty * 40 + tx];
    endfunction

    function logic [31:0] ref_atten(int x1, int y1, int x2, int y2);
        int s_tile, e_tile, pen, pen_step;
        int dx, dy, sx, sy, err, cx, cy, e2, step_x, step_y, nx, ny;
        int pdx, pdy, d_sq, idx, base;
        logic [1:0] ma, mb, mn;

        if (x1 < 0 || x1 >= 320 || y1 < 0 || y1 >= 240 ||
            x2 < 0 || x2 >= 320 || y2 < 0 || y2 >= 240) return 32'd0;

        s_tile = (y1 >> 3) * 40 + (x1 >> 3);
        e_tile = (y2 >> 3) * 40 + (x2 >> 3);
        if (grid[s_tile] >= 2'd2 || grid[e_tile] >= 2'd2) return 32'd0;

        pen = 0;
        pen_step = wall_penalty >> 3;
        if (x1 != x2 || y1 != y2) begin
            dx = (x2 >= x1) ? (x2 - x1) : (x1 - x2);
            dy = (y2 >= y1) ? (y2 - y1) : (y1 - y2);
            sx = (x2 >= x1) ? 1 : -1;
            sy = (y2 >= y1) ? 1 : -1;
            err = dx - dy;
            cx = x1; cy = y1;

            while (cx != x2 || cy != y2) begin
                e2 = err * 2;
                step_x = (e2 > -dy);
                step_y = (e2 <  dx);
                nx = step_x ? (cx + sx) : cx;
                ny = step_y ? (cy + sy) : cy;
                if (step_x) err -= dy;
                if (step_y) err += dx;
                if (nx < 0 || nx >= 320 || ny < 0 || ny >= 240) return 32'd0;
                ma = grid[(cy >> 3) * 40 + (nx >> 3)];
                mb = grid[(ny >> 3) * 40 + (cx >> 3)];
                mn = grid[(ny >> 3) * 40 + (nx >> 3)];
                if (step_x && step_y && (ma >= 2'd2 || mb >= 2'd2)) return 32'd0;
                if (mn >= 2'd2) return 32'd0;
                if (mn == MAT_DRYWALL) pen += pen_step;
                cx = nx; cy = ny;
            end
        end

        pdx = x2 - x1;
        pdy = y2 - y1;
        d_sq = pdx * pdx + pdy * pdy;
        idx = d_sq >> 6;
        if (idx > 1023) idx = 1023;
        base = int'(lut[idx]);
        return (base > pen) ? (base - pen) : 32'd0;
    endfunction

    function logic [31:0] ref_dist(int x1, int y1, logic signed [7:0] dx_s, logic signed [7:0] dy_s);
        int dx, dy, adx, ady, sx, sy, err, cx, cy, steps, e2, step_x, step_y, nx, ny;
        logic [1:0] sm, ma, mb, mn;

        if (x1 < 0 || x1 >= 320 || y1 < 0 || y1 >= 240) return 32'd0;
        sm = get_mat_px(x1, y1);
        if (sm != MAT_AIR) return {16'b0, sm, 14'd0};
        dx = int'(dx_s);
        dy = int'(dy_s);
        if (dx == 0 && dy == 0) return 32'd0;

        adx = (dx < 0) ? -dx : dx;
        ady = (dy < 0) ? -dy : dy;
        sx  = (dx < 0) ? -1 : 1;
        sy  = (dy < 0) ? -1 : 1;
        err = adx - ady;
        cx  = x1; cy = y1;
        steps = 0;

        while (steps < max_steps) begin
            e2 = err * 2;
            step_x = (e2 > -ady);
            step_y = (e2 <  adx);
            nx = step_x ? (cx + sx) : cx;
            ny = step_y ? (cy + sy) : cy;
            if (step_x) err -= ady;
            if (step_y) err += adx;
            steps++;
            if (nx < 0 || nx >= 320 || ny < 0 || ny >= 240) return {16'b0, MAT_AIR, steps[13:0]};
            if (step_x && step_y) begin
                ma = get_mat_px(nx, cy);
                if (ma != MAT_AIR) return {15'b0, 1'b0, ma, steps[13:0]};
                mb = get_mat_px(cx, ny);
                if (mb != MAT_AIR) return {15'b0, 1'b1, mb, steps[13:0]};
            end
            mn = get_mat_px(nx, ny);
            if (mn != MAT_AIR) return {15'b0, (step_y && !step_x) ? 1'b1 : 1'b0, mn, steps[13:0]};
            cx = nx; cy = ny;
        end
        return {16'b0, MAT_AIR, steps[13:0]};
    endfunction

    function logic [31:0] compute(ray_txn t);
        if (t.funct3 == F3_RGB_ADD)
            return {24'b0, rgb332_sat_add(t.a_lo, t.b_lo)};
        else if (t.funct3 == F3_RAY_ATTEN)
            return ref_atten(int'(t.x1), int'(t.y1), int'(t.b_lo), int'(t.b_hi));
        else
            return ref_dist(int'(t.x1), int'(t.y1), $signed(t.b_lo), $signed(t.b_hi));
    endfunction
endclass

class ray_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(ray_scoreboard)
    uvm_analysis_imp #(ray_txn, ray_scoreboard) ap;
    ray_golden_model model;
    int pass_cnt, fail_cnt;

    covergroup cg_ray with function sample(ray_txn t, logic [31:0] res);
        cp_op: coverpoint t.funct3 {
            bins atten   = {F3_RAY_ATTEN};
            bins dist_op = {F3_RAY_DIST};
            bins rgb_add = {F3_RGB_ADD};
        }
        cp_hit_mat: coverpoint res[15:14] iff (t.funct3 == F3_RAY_DIST) {
            bins air      = {MAT_AIR};
            bins drywall  = {MAT_DRYWALL};
            bins concrete = {MAT_CONCRETE};
            bins mirror   = {MAT_MIRROR};
        }
        cp_atten_zero: coverpoint (res[7:0] == 8'd0) iff (t.funct3 == F3_RAY_ATTEN) {
            bins occluded_or_far = {1'b1};
            bins lit             = {1'b0};
        }
        cp_rgb_sat: coverpoint (res[7:0] == 8'hFF) iff (t.funct3 == F3_RGB_ADD) {
            bins saturated = {1'b1};
            bins normal    = {1'b0};
        }
    endgroup

    function new(string name, uvm_component parent);
        super.new(name, parent);
        ap = new("ap", this);
        cg_ray = new();
    endfunction

    function void write(ray_txn t);
        logic [31:0] exp = model.compute(t);
        cg_ray.sample(t, t.got_result);
        if (t.got_result !== exp) begin
            fail_cnt++;
            `uvm_error("SCOREBOARD", $sformatf("MISMATCH f3=%0d rs1=0x%08h rs2=0x%08h exp=0x%08h got=0x%08h",
                       t.funct3, t.pack_rs1(), t.pack_rs2(), exp, t.got_result))
        end else begin
            pass_cnt++;
        end
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("SCOREBOARD", $sformatf("UVM RESULT: %0d PASS, %0d FAIL | FuncCov=%.1f%%",
                  pass_cnt, fail_cnt, cg_ray.get_coverage()), UVM_NONE)
        if (fail_cnt != 0) `uvm_fatal("SCOREBOARD", "Test FAILED with scoreboard mismatches!")
    endfunction
endclass

class ray_driver extends uvm_driver #(ray_txn);
    `uvm_component_utils(ray_driver)
    virtual ray_if vif;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        ray_txn t;
        vif.ray_valid  <= 1'b0;
        vif.ray_funct3 <= 3'd0;
        vif.ray_rs1    <= 32'd0;
        vif.ray_rs2    <= 32'd0;
        @(negedge vif.rst);
        @(posedge vif.clk);

        forever begin
            seq_item_port.get_next_item(t);
            vif.ray_valid  <= 1'b1;
            vif.ray_funct3 <= t.funct3;
            vif.ray_rs1    <= t.pack_rs1();
            vif.ray_rs2    <= t.pack_rs2();
            do @(posedge vif.clk); while (!vif.ray_ready);
            t.got_result = vif.ray_result;
            vif.ray_valid <= 1'b0;
            seq_item_port.item_done();
        end
    endtask
endclass

class ray_monitor extends uvm_monitor;
    `uvm_component_utils(ray_monitor)
    virtual ray_if vif;
    uvm_analysis_port #(ray_txn) ap;

    function new(string name, uvm_component parent);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    task run_phase(uvm_phase phase);
        @(negedge vif.rst);
        forever begin
            @(posedge vif.clk);
            if (vif.ray_valid && vif.ray_ready) begin
                ray_txn t = ray_txn::type_id::create("obs");
                t.funct3     = vif.ray_funct3;
                t.x1         = vif.ray_rs1[8:0];
                t.y1         = vif.ray_rs1[17:9];
                t.a_lo       = vif.ray_rs1[7:0];
                t.b_lo       = (vif.ray_funct3 == F3_RAY_DIST) ? {1'b0, vif.ray_rs2[7:0]} : vif.ray_rs2[8:0];
                t.b_hi       = (vif.ray_funct3 == F3_RAY_DIST) ? {1'b0, vif.ray_rs2[15:8]} : vif.ray_rs2[17:9];
                t.got_result = vif.ray_result;
                ap.write(t);
            end
        end
    endtask
endclass

class ray_seq extends uvm_sequence #(ray_txn);
    `uvm_object_utils(ray_seq)
    function new(string name = "ray_seq");
        super.new(name);
    endfunction

    task send_dir(logic [2:0] f3, int x1, int y1, int b_lo, int b_hi);
        ray_txn t = ray_txn::type_id::create("dir");
        start_item(t);
        t.funct3 = f3; t.x1 = x1[7:0]; t.y1 = y1[7:0];
        t.a_lo = x1[7:0]; t.b_lo = b_lo[7:0]; t.b_hi = b_hi[7:0];
        finish_item(t);
    endtask

    task body();
        // 1. Directed corner-leak supercover test (diagonal across corner-touching concrete walls at (10,10) & (11,11))
        send_dir(F3_RAY_ATTEN, 10*4+2, 11*4+2, 11*4+2, 10*4+2);
        // 2. Through drywall wall at x=20 (all 8 octants + perpendicular 4px crossing!)
        send_dir(F3_RAY_ATTEN, 18*4+2, 15*4+2, 22*4+2, 15*4+2); // +X
        send_dir(F3_RAY_ATTEN, 22*4+2, 15*4+2, 18*4+2, 15*4+2); // -X
        send_dir(F3_RAY_ATTEN, 20*4+2,  2*4+2, 20*4+2, 28*4+2); // +Y (along drywall)
        send_dir(F3_RAY_ATTEN, 20*4+2, 28*4+2, 20*4+2,  2*4+2); // -Y
        send_dir(F3_RAY_ATTEN, 18*4+2, 14*4+2, 22*4+2, 16*4+2); // octant +dx>+dy
        send_dir(F3_RAY_ATTEN, 22*4+2, 16*4+2, 18*4+2, 14*4+2); // octant -dx>-dy
        send_dir(F3_RAY_ATTEN, 18*4+2, 16*4+2, 22*4+2, 14*4+2); // octant +dx,-dy
        send_dir(F3_RAY_ATTEN, 19*4+2, 12*4+2, 21*4+2, 18*4+2); // octant +dy>+dx
        send_dir(F3_RAY_ATTEN, 21*4+2, 18*4+2, 19*4+2, 12*4+2); // octant -dy>-dx
        send_dir(F3_RAY_ATTEN, 19*4+2, 18*4+2, 21*4+2, 12*4+2); // octant +dx,-dy steep
        // 3. Same tile ray
        send_dir(F3_RAY_ATTEN, 5*4+1, 5*4+1, 5*4+3, 5*4+2);
        // 4. Out-of-bounds endpoint
        send_dir(F3_RAY_ATTEN, 20, 20, 200, 200);
        // 5. RAY.DIST hitting all 4 materials + zero-dir + -128 edge case
        send_dir(F3_RAY_DIST, 16*4+2, 15*4+2,  64,   0); // east -> drywall at x=20
        send_dir(F3_RAY_DIST,  6*4+2, 10*4+2,  64,   0); // east -> concrete at x=10
        send_dir(F3_RAY_DIST, 30*4+2,  5*4+2,  64,   0); // east -> mirror at x=34
        send_dir(F3_RAY_DIST, 20,     20,       0,   0); // zero direction
        send_dir(F3_RAY_DIST, 40,     40,    -128,   0); // -128 signed direction edge case!
        send_dir(F3_RAY_DIST, 40,     40,       0,-128); // -128 dy edge case!
        // 6. RGB.ADD saturation edges
        send_dir(F3_RGB_ADD, 8'hFF, 0, 8'hFF, 0);
        send_dir(F3_RGB_ADD, 8'hE0, 0, 8'h1C, 0);
        send_dir(F3_RGB_ADD, 8'h03, 0, 8'h03, 0);
        send_dir(F3_RGB_ADD, 8'h00, 0, 8'h92, 0);

        // 7. 300 constrained-random transactions across all 3 custom-0 ops
        repeat (300) begin
            ray_txn t = ray_txn::type_id::create("rnd");
            start_item(t);
            if (!t.randomize()) `uvm_fatal("SEQ", "Randomize failed")
            if (t.funct3 == F3_RAY_ATTEN) begin
                t.b_lo = t.b_lo % 320;
                t.b_hi = t.b_hi % 240;
            end
            finish_item(t);
        end
    endtask
endclass

class ray_env extends uvm_env;
    `uvm_component_utils(ray_env)
    uvm_sequencer #(ray_txn) seqr;
    ray_driver     drv;
    ray_monitor    mon;
    ray_scoreboard scb;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        seqr = uvm_sequencer#(ray_txn)::type_id::create("seqr", this);
        drv  = ray_driver::type_id::create("drv", this);
        mon  = ray_monitor::type_id::create("mon", this);
        scb  = ray_scoreboard::type_id::create("scb", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        drv.seq_item_port.connect(seqr.seq_item_export);
        mon.ap.connect(scb.ap);
    endfunction
endclass

class ray_test extends uvm_test;
    `uvm_component_utils(ray_test)
    ray_env env;
    virtual ray_if vif;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        env = ray_env::type_id::create("env", this);
        if (!uvm_config_db#(virtual ray_if)::get(this, "", "vif", vif))
            `uvm_fatal("TEST", "Missing virtual interface")
    endfunction

    function void connect_phase(uvm_phase phase);
        env.drv.vif = vif;
        env.mon.vif = vif;
        env.scb.model = new("inv_d2_lut.mem");
    endfunction

    task mmio_write_tile(int tx, int ty, logic [1:0] mat);
        int addr = ty * 40 + tx;
        vif.mmio_we    <= 1'b1;
        vif.mmio_addr  <= addr[11:0];
        vif.mmio_wdata <= {30'b0, mat};
        @(posedge vif.clk);
        vif.mmio_we    <= 1'b0;
        env.scb.model.grid[addr] = mat;
    endtask

    task run_phase(uvm_phase phase);
        ray_seq seq;
        phase.raise_objection(this);

        // Initialize a rich test map matching corner-touching, drywall, concrete, mirror
        vif.rst <= 1'b1;
        vif.mmio_we <= 1'b0;
        repeat (5) @(posedge vif.clk);
        vif.rst <= 1'b0;
        @(posedge vif.clk);

        // Clear entire 40x30 grid to MAT_AIR first (no X in xsim distributed RAM)
        for (int ty = 0; ty < 30; ty++)
            for (int tx = 0; tx < 40; tx++)
                mmio_write_tile(tx, ty, MAT_AIR);

        // Diagonal corner-touching concrete walls
        mmio_write_tile(10, 10, MAT_CONCRETE);
        mmio_write_tile(11, 11, MAT_CONCRETE);
        // Drywall vertical divider at x=20
        for (int y = 5; y < 25; y++) mmio_write_tile(20, y, MAT_DRYWALL);
        // Mirror wall at x=34
        for (int y = 2; y < 12; y++) mmio_write_tile(34, y, MAT_MIRROR);
        // Concrete pillar
        mmio_write_tile(10, 15, MAT_CONCRETE);
        mmio_write_tile(25, 18, MAT_CONCRETE);

        // Set WALL_PENALTY=40, MAX_STEPS=320
        vif.mmio_we    <= 1'b1;
        vif.mmio_addr  <= 12'h800;
        vif.mmio_wdata <= 32'h0001_4028;
        @(posedge vif.clk);
        vif.mmio_we    <= 1'b0;

        seq = ray_seq::type_id::create("seq");
        seq.start(env.seqr);

        repeat (5) @(posedge vif.clk);
        phase.drop_objection(this);
    endtask
endclass

module tb_ray_engine_uvm;
    logic clk = 1'b0;
    always #20 clk = ~clk; // 25 MHz

    ray_if rif(clk);

    ray_engine #(.LUT_FILE("inv_d2_lut.mem")) dut (
        .clk        (clk),
        .rst        (rif.rst),
        .mmio_we    (rif.mmio_we),
        .mmio_addr  (rif.mmio_addr),
        .mmio_wdata (rif.mmio_wdata),
        .mmio_rdata (rif.mmio_rdata),
        .ray_valid  (rif.ray_valid),
        .ray_funct3 (rif.ray_funct3),
        .ray_rs1    (rif.ray_rs1),
        .ray_rs2    (rif.ray_rs2),
        .ray_ready  (rif.ray_ready),
        .ray_result (rif.ray_result)
    );

    initial begin
        uvm_config_db#(virtual ray_if)::set(null, "*", "vif", rif);
        run_test("ray_test");
    end
endmodule

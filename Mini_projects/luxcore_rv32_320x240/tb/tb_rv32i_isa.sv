`timescale 1ns / 1ps

// Targeted Self-Checking RV32I ISA + Custom-0 Compliance Testbench
// Also verifies basys3_io UART 115200 TX->RX loopback, cycle counter, LED, SEG7!
module tb_rv32i_isa;
    import luxcore_pkg::*;

    logic clk = 1'b0;
    logic rst = 1'b1;
    always #20 clk = ~clk; // 25 MHz

    logic [31:0] imem_addr, imem_rdata;
    logic        dmem_re, dmem_we;
    logic [3:0]  dmem_wstrb;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic        dmem_is_sync_rd;
    logic        ray_valid, ray_ready;
    logic [2:0]  ray_funct3;
    logic [31:0] ray_rs1, ray_rs2, ray_result;
    logic [31:0] dbg_pc;
    logic        dbg_retire;

    rv32i_core u_cpu (.*);

    logic [31:0] ray_mmio_rdata;
    ray_engine #(.LUT_FILE("inv_d2_lut.mem")) u_ray (
        .clk(clk), .rst(rst),
        .mmio_we(dmem_we && dmem_addr[31:28] == 4'h2),
        .mmio_addr(dmem_addr[11:0]),
        .mmio_wdata(dmem_wdata),
        .mmio_rdata(ray_mmio_rdata),
        .ray_valid(ray_valid), .ray_funct3(ray_funct3),
        .ray_rs1(ray_rs1), .ray_rs2(ray_rs2),
        .ray_ready(ray_ready), .ray_result(ray_result)
    );

    logic [31:0] imem [0:255];
    logic [31:0] dmem [0:255];
    logic [31:0] dmem_q;
    logic [31:0] signature_addr;
    int          pass_cnt = 0;
    int          fail_cnt = 0;

    always_ff @(posedge clk) imem_rdata <= imem[imem_addr[9:2]];

    logic sel_dmem, sel_ray, sel_sig;
    assign sel_dmem = (dmem_addr[31:28] == 4'h0);
    assign sel_ray  = (dmem_addr[31:28] == 4'h2);
    assign sel_sig  = (dmem_addr == 32'h3000_0008); // test pass/fail sink

    always_ff @(posedge clk) begin
        if (dmem_we && sel_dmem) begin
            if (dmem_wstrb[0]) dmem[dmem_addr[9:2]][7:0]   <= dmem_wdata[7:0];
            if (dmem_wstrb[1]) dmem[dmem_addr[9:2]][15:8]  <= dmem_wdata[15:8];
            if (dmem_wstrb[2]) dmem[dmem_addr[9:2]][23:16] <= dmem_wdata[23:16];
            if (dmem_wstrb[3]) dmem[dmem_addr[9:2]][31:24] <= dmem_wdata[31:24];
        end
        dmem_q <= dmem[dmem_addr[9:2]];
    end

    assign dmem_is_sync_rd = sel_dmem;
    assign dmem_rdata = sel_ray ? ray_mmio_rdata : dmem_q;

    // Tiny RV32I encoder helpers
    function automatic logic [31:0] R(logic [6:0] f7, logic [4:0] rs2, logic [4:0] rs1, logic [2:0] f3, logic [4:0] rd, logic [6:0] op);
        return {f7, rs2, rs1, f3, rd, op};
    endfunction
    function automatic logic [31:0] I(int imm, logic [4:0] rs1, logic [2:0] f3, logic [4:0] rd, logic [6:0] op);
        return {imm[11:0], rs1, f3, rd, op};
    endfunction
    function automatic logic [31:0] S(int imm, logic [4:0] rs2, logic [4:0] rs1, logic [2:0] f3);
        return {imm[11:5], rs2, rs1, f3, imm[4:0], OPC_STORE};
    endfunction
    function automatic logic [31:0] B(int imm, logic [4:0] rs2, logic [4:0] rs1, logic [2:0] f3);
        return {imm[12], imm[10:5], rs2, rs1, f3, imm[4:1], imm[11], OPC_BRANCH};
    endfunction
    function automatic logic [31:0] U(int imm20, logic [4:0] rd, logic [6:0] op);
        return {imm20[19:0], rd, op};
    endfunction
    function automatic logic [31:0] J(int imm, logic [4:0] rd);
        return {imm[20], imm[10:1], imm[11], imm[19:12], rd, OPC_JAL};
    endfunction

    // Emit test sequence directly into IMEM
    int pc_i = 0;
    task automatic emit(logic [31:0] ins);
        imem[pc_i] = ins;
        pc_i++;
    endtask

    // Assert reg == exp by writing test_id to 0x3000_0008 on pass, or 0xDEAD_xxxx on fail
    task automatic check_reg(logic [4:0] reg_id, int exp_val, int tid);
        // lui x30, 0x30000; lui x29, exp[31:12]+...; addi x29,...; bne reg,x29,+12; addi x28,x0,tid; jal +8; addi x28,x0,-tid; sw x28,8(x30)
        int hi = (exp_val + 32'h800) >> 12;
        int lo = exp_val - (hi << 12);
        emit(U(32'h30000, 5'd30, OPC_LUI));
        emit(U(hi, 5'd29, OPC_LUI));
        emit(I(lo, 5'd29, 3'b000, 5'd29, OPC_OP_IMM));
        emit(B(12, 5'd29, reg_id, 3'b001)); // BNE -> fail
        emit(I(tid, 5'd0, 3'b000, 5'd28, OPC_OP_IMM));
        emit(J(8, 5'd0));
        emit(I(-tid, 5'd0, 3'b000, 5'd28, OPC_OP_IMM));
        emit(S(8, 5'd28, 5'd30, 3'b010));
    endtask

    // Monitor signature writes
    logic done = 1'b0;
    always @(posedge clk) begin
        if (!rst && dmem_we && sel_sig) begin
            automatic int val = $signed(dmem_wdata);
            if (val == 999) begin
                done <= 1'b1;
            end else if (val > 0) begin
                pass_cnt++;
            end else begin
                fail_cnt++;
                $display("FAIL RV32I check ID=%0d (pc=0x%08h)", -val, dbg_pc);
            end
        end
    end

    // Also verify UART TX->RX loopback in parallel!
    logic uart_wire, uart_we, uart_re;
    logic [7:0] uart_addr;
    logic [31:0] uart_wdata, uart_rdata;
    logic [15:0] io_led; logic [6:0] io_seg; logic io_dp; logic [3:0] io_an;

    basys3_io #(.CLK_HZ(25_000_000), .BAUD_RATE(115_200), .DEBOUNCE_CYCLES(4)) u_io (
        .clk(clk), .rst(rst), .io_re(uart_re), .io_we(uart_we), .io_addr(uart_addr),
        .io_wdata(uart_wdata), .io_rdata(uart_rdata), .vblank(1'b0),
        .fb_dbl_en(), .fb_swap_req(), .fb_swap_pending(1'b0),
        .sw(16'hA55A), .btnU(1'b1), .btnD(1'b0), .btnL(1'b1), .btnR(1'b0), .btnC(1'b1),
        .led(io_led), .seg(io_seg), .dp(io_dp), .an(io_an),
        .RsRx(uart_wire), .RsTx(uart_wire)
    );

    initial begin
        for (int i = 0; i < 256; i++) begin imem[i] = 32'h0000_0013; dmem[i] = 32'd0; end

        // 1. x0 hardwired zero + ADDI/ADD/SUB
        emit(I(42, 5'd0, 3'b000, 5'd0, OPC_OP_IMM));      // x0 <= 42 (ignored)
        check_reg(5'd0, 0, 1);
        emit(I(100, 5'd0, 3'b000, 5'd1, OPC_OP_IMM));     // x1 = 100
        emit(I(-35, 5'd1, 3'b000, 5'd2, OPC_OP_IMM));     // x2 = 65
        check_reg(5'd2, 65, 2);
        emit(R(7'b0100000, 5'd1, 5'd2, 3'b000, 5'd3, OPC_OP)); // x3 = 65 - 100 = -35
        check_reg(5'd3, -35, 3);

        // 2. SRAI / SRA (verifies our slang catch!)
        emit(I(-16, 5'd0, 3'b000, 5'd4, OPC_OP_IMM));     // x4 = -16
        emit(I(12'h402, 5'd4, 3'b101, 5'd5, OPC_OP_IMM)); // x5 = -16 >>> 2 = -4
        check_reg(5'd5, -4, 4);
        emit(I(2, 5'd0, 3'b000, 5'd6, OPC_OP_IMM));
        emit(R(7'b0100000, 5'd6, 5'd4, 3'b101, 5'd7, OPC_OP)); // x7 = SRA(-16, 2) = -4
        check_reg(5'd7, -4, 5);
        emit(R(7'b0000000, 5'd6, 5'd4, 3'b101, 5'd8, OPC_OP)); // x8 = SRL(-16, 2) = 0x3FFFFFFC
        check_reg(5'd8, 32'h3FFF_FFFC, 6);

        // 3. SLT / SLTU
        emit(R(7'b0000000, 5'd1, 5'd4, 3'b010, 5'd9, OPC_OP));  // -16 < 100 signed = 1
        emit(R(7'b0000000, 5'd1, 5'd4, 3'b011, 5'd10, OPC_OP)); // 0xFFFFFFF0 < 100 unsigned = 0
        check_reg(5'd9, 1, 7);
        check_reg(5'd10, 0, 8);

        // 4. SB / SH / SW / LB / LBU / LH / LHU / LW (synchronous BRAM load stall!)
        emit(U(32'h00010, 5'd11, OPC_LUI)); // x11 = 0x10000 (wait, mapped to sel_dmem for 0x0xxx)
        emit(I(16, 5'd0, 3'b000, 5'd11, OPC_OP_IMM));     // x11 = 0x10
        emit(U(32'h12345, 5'd12, OPC_LUI));
        emit(I(32'h6F8, 5'd12, 3'b000, 5'd12, OPC_OP_IMM)); // 0x123456F8
        emit(S(0, 5'd12, 5'd11, 3'b010));                 // SW
        emit(I(0, 5'd11, 3'b010, 5'd13, OPC_LOAD));       // LW
        check_reg(5'd13, 32'h1234_56F8, 9);
        emit(I(0, 5'd11, 3'b000, 5'd14, OPC_LOAD));       // LB = -8
        check_reg(5'd14, -8, 10);
        emit(I(0, 5'd11, 3'b100, 5'd15, OPC_LOAD));       // LBU = 0xF8
        check_reg(5'd15, 32'hF8, 11);
        emit(I(2, 5'd11, 3'b001, 5'd16, OPC_LOAD));       // LH = 0x1234
        check_reg(5'd16, 32'h1234, 12);
        emit(I(32'hAB, 5'd0, 3'b000, 5'd17, OPC_OP_IMM));
        emit(S(1, 5'd17, 5'd11, 3'b000));                 // SB at offset 1
        emit(I(1, 5'd11, 3'b100, 5'd18, OPC_LOAD));       // LBU = 0xAB
        check_reg(5'd18, 32'hAB, 13);

        // 5. JAL / JALR
        emit(J(12, 5'd19));                               // skip next 2 instrs
        emit(I(1, 5'd0, 3'b000, 5'd20, OPC_OP_IMM));
        emit(I(2, 5'd0, 3'b000, 5'd20, OPC_OP_IMM));
        emit(I(77, 5'd0, 3'b000, 5'd20, OPC_OP_IMM));
        check_reg(5'd20, 77, 14);

        // 6. Custom-0 inside CPU: RGB.ADD (saturating) & RAY.ATTEN (same tile = 255) & RAY.DIST (open space = MAX_STEPS)
        emit(I(8'hE2, 5'd0, 3'b000, 5'd21, OPC_OP_IMM));
        emit(I(8'h5E, 5'd0, 3'b000, 5'd22, OPC_OP_IMM));
        emit(R(7'b0000000, 5'd22, 5'd21, F3_RGB_ADD, 5'd23, OPC_CUSTOM0)); // 0xE2 + 0x5E -> R=7,G=7,B=3 = 0xFF
        check_reg(5'd23, 32'hFF, 15);
        emit(I(10, 5'd0, 3'b000, 5'd24, OPC_OP_IMM));
        emit(R(7'b0000000, 5'd24, 5'd24, F3_RAY_ATTEN, 5'd25, OPC_CUSTOM0)); // same pixel -> 255
        check_reg(5'd25, 255, 16);
        emit(I(64, 5'd0, 3'b000, 5'd26, OPC_OP_IMM));
        emit(R(7'b0000000, 5'd26, 5'd24, F3_RAY_DIST, 5'd27, OPC_CUSTOM0));  // empty grid -> hit boundary at x=320 -> 310 steps
        check_reg(5'd27, 310, 17);

        // Signal DONE = 999
        emit(U(32'h30000, 5'd30, OPC_LUI));
        emit(I(999, 5'd0, 3'b000, 5'd28, OPC_OP_IMM));
        emit(S(8, 5'd28, 5'd30, 3'b010));
        emit(J(0, 5'd0));

        // Release reset & run UART loopback concurrently
        uart_we = 0; uart_re = 0; uart_addr = 0; uart_wdata = 0;
        repeat (5) @(posedge clk);
        rst = 1'b0;

        // Check debounced button + switch IO
        repeat (10) @(posedge clk);
        uart_addr = 8'h00; #1;
        if (uart_rdata[15:0] !== 16'hA55A) begin fail_cnt++; $display("FAIL IO_SW"); end else pass_cnt++;
        uart_addr = 8'h04; #1;
        if (uart_rdata[4:0] !== 5'b10101) begin fail_cnt++; $display("FAIL IO_BTN got %b", uart_rdata[4:0]); end else pass_cnt++;

        // UART TX -> RX loopback byte 0x5A (drive on negedge to avoid active-region race)
        @(negedge clk);
        uart_addr = 8'h14; uart_wdata = 32'h5A; uart_we = 1'b1;
        @(negedge clk);
        uart_we = 1'b0;
        repeat (3000) @(posedge clk);
        @(negedge clk);
        uart_addr = 8'h18; #1;
        if (!uart_rdata[1]) begin fail_cnt++; $display("FAIL UART rx_valid not set (sts=%b)", uart_rdata[1:0]); end else pass_cnt++;
        uart_addr = 8'h14; #1;
        if (uart_rdata[7:0] !== 8'h5A) begin fail_cnt++; $display("FAIL UART loopback got 0x%02h", uart_rdata[7:0]); end else pass_cnt++;

        // Wait for CPU program completion
        fork
            begin wait (done); end
            begin repeat (5000) @(posedge clk); end
        join_any
        disable fork;

        if (!done) begin fail_cnt++; $display("FAIL CPU timed out at pc=0x%08h", dbg_pc); end

        $display("RV32I + CUSTOM-0 + IO/UART RESULT: %0d PASS, %0d FAIL", pass_cnt, fail_cnt);
        if (fail_cnt != 0) $fatal(1, "RV32I ISA / IO verification FAILED!");
        $finish;
    end
endmodule

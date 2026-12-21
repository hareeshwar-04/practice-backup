`timescale 1ns / 1ps

// Basys 3 Peripheral & I/O Controller (0x3000_xxxx)
// +0x00 R   : IO_SW     [15:0] slide switches
// +0x04 R   : IO_BTN    [4:0]  debounced buttons ([0]=U,[1]=D,[2]=L,[3]=R,[4]=C)
// +0x08 W   : IO_LED    [15:0] onboard LEDs
// +0x0C W   : IO_SEG7   [15:0] 4-digit hex value for 7-segment display
// +0x10 R   : IO_CYCLES [31:0] free-running hardware cycle counter
// +0x14 R/W : IO_UART   [7:0]  TX/RX data byte
// +0x18 R   : IO_UART_S [1:0]  [0]=tx_busy, [1]=rx_valid
// +0x1C R   : IO_VBLANK  [0]    vblank flag (personal improvement for FPS/timing)
// +0x20 R/W : IO_FB_CTRL [0]    fb_dbl_en (1=tear-free double-buffer, 0=direct single)
//                        [1]    W1: request vsync-latched swap | R: swap_pending
module basys3_io #(
    parameter int CLK_HZ          = 25_000_000,
    parameter int BAUD_RATE       = 115_200,
    parameter int DEBOUNCE_CYCLES = 250_000, // 10 ms @ 25 MHz (override small in sim)
    parameter int SEG_MUX_BIT     = 14       // 25MHz / 2^16 ~ 381 Hz per digit
) (
    input  logic        clk,
    input  logic        rst,

    // MMIO bus (0x3000_xxxx)
    input  logic        io_re,
    input  logic        io_we,
    input  logic [7:0]  io_addr,
    input  logic [31:0] io_wdata,
    output logic [31:0] io_rdata,

    // Status input from VGA subsystem
    input  logic        vblank,
    output logic        fb_dbl_en,
    output logic        fb_swap_req,
    input  logic        fb_swap_pending = 1'b0,

    // Physical Basys 3 pins
    input  logic [15:0] sw,
    input  logic        btnU,
    input  logic        btnD,
    input  logic        btnL,
    input  logic        btnR,
    input  logic        btnC,
    output logic [15:0] led,
    output logic [6:0]  seg,
    output logic        dp,
    output logic [3:0]  an,
    input  logic        RsRx,
    output logic        RsTx
);
    // -------------------------------------------------------------------------
    // Synchronize switches
    // -------------------------------------------------------------------------
    logic [15:0] sw_s1, sw_sync;
    always_ff @(posedge clk) begin
        if (rst) begin
            sw_s1   <= 16'd0;
            sw_sync <= 16'd0;
        end else begin
            sw_s1   <= sw;
            sw_sync <= sw_s1;
        end
    end

    // -------------------------------------------------------------------------
    // Synchronize + debounce 5 push-buttons: [0]=U, [1]=D, [2]=L, [3]=R, [4]=C
    // -------------------------------------------------------------------------
    logic [4:0] btn_raw, btn_s1, btn_s2, btn_deb;
    assign btn_raw = {btnC, btnR, btnL, btnD, btnU};

    localparam int DB_W = (DEBOUNCE_CYCLES > 1) ? $clog2(DEBOUNCE_CYCLES + 1) : 1;
    logic [DB_W-1:0] db_cnt [0:4];

    integer bi;
    always_ff @(posedge clk) begin
        if (rst) begin
            btn_s1  <= 5'd0;
            btn_s2  <= 5'd0;
            btn_deb <= 5'd0;
            for (bi = 0; bi < 5; bi = bi + 1) db_cnt[bi] <= '0;
        end else begin
            btn_s1 <= btn_raw;
            btn_s2 <= btn_s1;
            for (bi = 0; bi < 5; bi = bi + 1) begin
                if (btn_s2[bi] == btn_deb[bi]) begin
                    db_cnt[bi] <= '0;
                end else if (db_cnt[bi] >= DB_W'(DEBOUNCE_CYCLES - 1)) begin
                    btn_deb[bi] <= btn_s2[bi];
                    db_cnt[bi]  <= '0;
                end else begin
                    db_cnt[bi] <= db_cnt[bi] + 1'b1;
                end
            end
        end
    end

    // -------------------------------------------------------------------------
    // Free-running 32-bit cycle counter
    // -------------------------------------------------------------------------
    logic [31:0] cycle_cnt;
    always_ff @(posedge clk) begin
        if (rst) cycle_cnt <= 32'd0;
        else     cycle_cnt <= cycle_cnt + 32'd1;
    end

    // -------------------------------------------------------------------------
    // LED & 7-Segment Registers
    // -------------------------------------------------------------------------
    logic [15:0] seg7_val;

    always_ff @(posedge clk) begin
        fb_swap_req <= 1'b0;
        if (rst) begin
            led       <= 16'd0;
            seg7_val  <= 16'd0;
            fb_dbl_en <= 1'b0;
        end else if (io_we) begin
            case (io_addr)
                8'h08: led      <= io_wdata[15:0];
                8'h0C: seg7_val <= io_wdata[15:0];
                8'h20: begin
                    fb_dbl_en   <= io_wdata[0];
                    fb_swap_req <= io_wdata[1];
                end
                default: ;
            endcase
        end
    end

    // Multiplexed 4-digit hex 7-segment driver (active-low an, seg, dp)
    logic [SEG_MUX_BIT+1:0] mux_cnt;
    logic [1:0] seg_sel;
    logic [3:0] nib;

    always_ff @(posedge clk) begin
        if (rst) mux_cnt <= '0;
        else     mux_cnt <= mux_cnt + 1'b1;
    end
    assign seg_sel = mux_cnt[SEG_MUX_BIT+1:SEG_MUX_BIT];

    always_comb begin
        an = 4'b1111;
        an[seg_sel] = 1'b0;
        nib = seg7_val[seg_sel*4 +: 4];
        case (nib)
            4'h0: seg = 7'b1000000;
            4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;
            4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;
            4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;
            4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;
            4'h9: seg = 7'b0010000;
            4'hA: seg = 7'b0001000;
            4'hB: seg = 7'b0000011;
            4'hC: seg = 7'b1000110;
            4'hD: seg = 7'b0100001;
            4'hE: seg = 7'b0000110;
            default: seg = 7'b0001110;
        endcase
    end
    assign dp = 1'b1;

    // -------------------------------------------------------------------------
    // UART 115200 8N1 TX & RX
    // -------------------------------------------------------------------------
    localparam int CLKS_PER_BIT = CLK_HZ / BAUD_RATE;
    localparam int UART_W = $clog2(CLKS_PER_BIT + 1);

    // TX
    logic [9:0]        tx_shift;
    logic [3:0]        tx_bit;
    logic [UART_W-1:0] tx_cnt;
    logic              tx_busy;

    assign RsTx = tx_busy ? tx_shift[0] : 1'b1;

    always_ff @(posedge clk) begin
        if (rst) begin
            tx_busy  <= 1'b0;
            tx_shift <= 10'h3FF;
            tx_bit   <= 4'd0;
            tx_cnt   <= '0;
        end else if (!tx_busy) begin
            if (io_we && io_addr == 8'h14) begin
                tx_shift <= {1'b1, io_wdata[7:0], 1'b0}; // stop, data, start
                tx_bit   <= 4'd0;
                tx_cnt   <= '0;
                tx_busy  <= 1'b1;
            end
        end else begin
            if (tx_cnt == UART_W'(CLKS_PER_BIT - 1)) begin
                tx_cnt   <= '0;
                tx_shift <= {1'b1, tx_shift[9:1]};
                if (tx_bit == 4'd9) begin
                    tx_busy <= 1'b0;
                end else begin
                    tx_bit <= tx_bit + 4'd1;
                end
            end else begin
                tx_cnt <= tx_cnt + 1'b1;
            end
        end
    end

    // RX
    logic              rx_s1, rx_s2;
    logic              rx_active, rx_valid;
    logic [3:0]        rx_bit;
    logic [UART_W-1:0] rx_cnt;
    logic [7:0]        rx_shift, rx_data;

    always_ff @(posedge clk) begin
        if (rst) begin
            rx_s1     <= 1'b1;
            rx_s2     <= 1'b1;
            rx_active <= 1'b0;
            rx_valid  <= 1'b0;
            rx_bit    <= 4'd0;
            rx_cnt    <= '0;
            rx_shift  <= 8'd0;
            rx_data   <= 8'd0;
        end else begin
            rx_s1 <= RsRx;
            rx_s2 <= rx_s1;

            if (io_re && io_addr == 8'h14) begin
                rx_valid <= 1'b0;
            end

            if (!rx_active) begin
                if (!rx_s2) begin // start bit falling edge
                    rx_active <= 1'b1;
                    rx_cnt    <= UART_W'(CLKS_PER_BIT / 2);
                    rx_bit    <= 4'd0;
                end
            end else if (rx_cnt == UART_W'(CLKS_PER_BIT - 1)) begin
                rx_cnt <= '0;
                if (rx_bit == 4'd0) begin
                    // Verify start bit still low
                    if (!rx_s2) rx_bit <= 4'd1;
                    else        rx_active <= 1'b0;
                end else if (rx_bit <= 4'd8) begin
                    rx_shift <= {rx_s2, rx_shift[7:1]};
                    rx_bit   <= rx_bit + 4'd1;
                end else begin
                    // Stop bit
                    rx_data   <= rx_shift;
                    rx_valid  <= 1'b1;
                    rx_active <= 1'b0;
                end
            end else begin
                rx_cnt <= rx_cnt + 1'b1;
            end
        end
    end

    // -------------------------------------------------------------------------
    // MMIO Read Mux (zero-latency combinational)
    // -------------------------------------------------------------------------
    always_comb begin
        case (io_addr)
            8'h00:   io_rdata = {16'd0, sw_sync};
            8'h04:   io_rdata = {27'd0, btn_deb};
            8'h08:   io_rdata = {16'd0, led};
            8'h0C:   io_rdata = {16'd0, seg7_val};
            8'h10:   io_rdata = cycle_cnt;
            8'h14:   io_rdata = {24'd0, rx_data};
            8'h18:   io_rdata = {30'd0, rx_valid, tx_busy};
            8'h1C:   io_rdata = {31'd0, vblank};
            8'h20:   io_rdata = {30'd0, fb_swap_pending, fb_dbl_en};
            default: io_rdata = 32'd0;
        endcase
    end
endmodule

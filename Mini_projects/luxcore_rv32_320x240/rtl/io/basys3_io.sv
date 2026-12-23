`timescale 1ns / 1ps

// Basys 3 Peripheral & I/O Controller (0x3000_xxxx)
// +0x00 R   : IO_SW      [15:0] slide switches
// +0x04 R   : IO_BTN     [4:0]  debounced buttons ([0]=U,[1]=D,[2]=L,[3]=R,[4]=C)
// +0x08 W   : IO_LED     [15:0] onboard LEDs
// +0x0C W   : IO_SEG7    [15:0] 4-digit hex value for 7-segment display
// +0x10 R   : IO_CYCLES  [31:0] free-running hardware cycle counter
// +0x14 R/W : IO_UART    [7:0]  TX/RX data byte
// +0x18 R   : IO_UART_S  [1:0]  [0]=tx_busy, [1]=rx_valid
// +0x1C R   : IO_VBLANK  [0]    vblank flag
// +0x20 R/W : IO_FB_CTRL [0]    fb_dbl_en | [1] W1:swap_req / R:swap_pending
module basys3_io #(
    parameter int CLK_HZ          = 25_000_000,
    parameter int BAUD_RATE       = 115_200,
    parameter int DEBOUNCE_CYCLES = 250_000,
    parameter int SEG_MUX_BIT     = 14
) (
    input  logic        clk,
    input  logic        rst,

    // MMIO bus (0x3000_xxxx)
    input  logic        io_re,
    input  logic        io_we,
    input  logic [7:0]  io_addr,
    input  logic [31:0] io_wdata,
    output logic [31:0] io_rdata,

    // VGA status & double-buffer handshake (explicit ports, no defaults)
    input  logic        vblank,
    output logic        fb_dbl_en,
    output logic        fb_swap_req,
    input  logic        fb_swap_pending,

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
    // 2-FF switch synchronizer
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

    // 5 debounced push-buttons: [0]=U, [1]=D, [2]=L, [3]=R, [4]=C
    logic [4:0] btn_raw, btn_deb;
    assign btn_raw = {btnC, btnR, btnL, btnD, btnU};

    genvar gi;
    generate
        for (gi = 0; gi < 5; gi = gi + 1) begin : g_btn
            btn_debounce #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_db (
                .clk     (clk),
                .rst     (rst),
                .btn_in  (btn_raw[gi]),
                .btn_out (btn_deb[gi])
            );
        end
    endgenerate

    // Free-running 32-bit hardware cycle counter
    logic [31:0] cycle_cnt;
    always_ff @(posedge clk) begin
        if (rst) cycle_cnt <= 32'd0;
        else     cycle_cnt <= cycle_cnt + 32'd1;
    end

    // Output control registers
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

    // 4-digit hex 7-segment display driver
    seg7_driver #(.SEG_MUX_BIT(SEG_MUX_BIT)) u_seg7 (
        .clk (clk),
        .rst (rst),
        .val (seg7_val),
        .seg (seg),
        .dp  (dp),
        .an  (an)
    );

    // UART TX & RX
    logic       tx_busy, rx_valid;
    logic [7:0] rx_data;

    uart_tx #(.CLK_HZ(CLK_HZ), .BAUD_RATE(BAUD_RATE)) u_tx (
        .clk      (clk),
        .rst      (rst),
        .tx_start (io_we && io_addr == 8'h14),
        .tx_data  (io_wdata[7:0]),
        .tx_busy  (tx_busy),
        .tx_line  (RsTx)
    );

    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD_RATE(BAUD_RATE)) u_rx (
        .clk         (clk),
        .rst         (rst),
        .rx_line     (RsRx),
        .rx_read_clr (io_re && io_addr == 8'h14),
        .rx_data     (rx_data),
        .rx_valid    (rx_valid)
    );

    // Zero-latency MMIO read mux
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

`timescale 1ns / 1ps

// LuxCore-RV32 VGA Display Subsystem
// - Standard 640x480 @ 60 Hz (800x525 total, negative HSYNC/VSYNC)
// - Dual-port 160x120 byte framebuffer (0x1000_0000, 19,200 B)
// - 256 x 12-bit Palette CLUT (0x1001_0000, word-aligned idx << 2)
// - 80x4 ASCII HUD text overlay (0x1002_0000, 320 B) + 8x8 font ROM
// - Top 16 scanlines = HUD rows 0,1; Bottom 16 scanlines = HUD rows 2,3
// - Exact 2-stage pipeline alignment for BRAM + CLUT + HUD latency
module vga_subsystem #(
    parameter string FONT_FILE = "font8x8.mem"
) (
    input  logic        clk,          // 25 MHz single pixel/system clock
    input  logic        rst,

    // CPU MMIO interface (0x1xxx_xxxx)
    input  logic        fb_we,
    input  logic [14:0] fb_addr,      // 0..19199
    input  logic [7:0]  fb_wdata,
    output logic [7:0]  fb_rdata,     // synchronous 1-cycle read

    input  logic        clut_we,
    input  logic [7:0]  clut_addr,    // 0..255
    input  logic [11:0] clut_wdata,   // {R[3:0], G[3:0], B[3:0]}

    input  logic        hud_we,
    input  logic [8:0]  hud_addr,     // 0..319
    input  logic [7:0]  hud_wdata,
    output logic [7:0]  hud_rdata,    // synchronous 1-cycle read

    // Status to IO block + tear-free double-buffer handshake
    output logic        vblank,
    input  logic        fb_dbl_en = 1'b0,
    input  logic        fb_swap_req = 1'b0,
    output logic        fb_swap_pending,

    // Physical VGA pins
    output logic [3:0]  vgaRed,
    output logic [3:0]  vgaGreen,
    output logic [3:0]  vgaBlue,
    output logic        Hsync,
    output logic        Vsync
);
    // -------------------------------------------------------------------------
    // 640x480 @ 60Hz timing counters (clk = 25.0 MHz pixel clock)
    // -------------------------------------------------------------------------
    localparam int H_DISP  = 640;
    localparam int H_FP    = 16;
    localparam int H_SYNC  = 96;
    localparam int H_BP    = 48;
    localparam int H_TOTAL = H_DISP + H_FP + H_SYNC + H_BP; // 800

    localparam int V_DISP  = 480;
    localparam int V_FP    = 10;
    localparam int V_SYNC  = 2;
    localparam int V_BP    = 33;
    localparam int V_TOTAL = V_DISP + V_FP + V_SYNC + V_BP; // 525

    logic [9:0] h_cnt, v_cnt;

    always_ff @(posedge clk) begin
        if (rst) begin
            h_cnt <= 10'd0;
            v_cnt <= 10'd0;
        end else if (h_cnt == H_TOTAL - 1) begin
            h_cnt <= 10'd0;
            if (v_cnt == V_TOTAL - 1)
                v_cnt <= 10'd0;
            else
                v_cnt <= v_cnt + 10'd1;
        end else begin
            h_cnt <= h_cnt + 10'd1;
        end
    end

    assign vblank = (v_cnt >= V_DISP);

    logic hs_s0, vs_s0, vo_s0;
    assign hs_s0 = ~((h_cnt >= (H_DISP + H_FP)) && (h_cnt < (H_DISP + H_FP + H_SYNC)));
    assign vs_s0 = ~((v_cnt >= (V_DISP + V_FP)) && (v_cnt < (V_DISP + V_FP + V_SYNC)));
    assign vo_s0 = (h_cnt < H_DISP) && (v_cnt < V_DISP);

    // -------------------------------------------------------------------------
    // Dual-bank 160x120 byte Framebuffer (2 x 19,200 bytes -> BRAM)
    //   When fb_dbl_en == 0: both CPU and VGA use bank 0 (shows live SW sweep!)
    //   When fb_dbl_en == 1: CPU writes back bank, VGA reads front bank,
    //                        swap latches cleanly on rising vblank -> ZERO TEAR!
    // -------------------------------------------------------------------------
    (* ram_style = "block" *) logic [7:0] fb_mem0 [0:19199];
    (* ram_style = "block" *) logic [7:0] fb_mem1 [0:19199];

    logic vblank_d, front_bank, swap_pend_q;
    logic cpu_bank, vga_bank;

    always_ff @(posedge clk) begin
        if (rst) begin
            vblank_d    <= 1'b0;
            front_bank  <= 1'b0;
            swap_pend_q <= 1'b0;
        end else begin
            vblank_d <= vblank;
            if (!fb_dbl_en) begin
                front_bank  <= 1'b0;
                swap_pend_q <= 1'b0;
            end else begin
                if (fb_swap_req)
                    swap_pend_q <= 1'b1;
                if (vblank && !vblank_d && (swap_pend_q || fb_swap_req)) begin
                    front_bank  <= ~front_bank;
                    swap_pend_q <= 1'b0;
                end
            end
        end
    end

    assign fb_swap_pending = swap_pend_q;
    assign cpu_bank = fb_dbl_en ? ~front_bank : 1'b0;
    assign vga_bank = fb_dbl_en ?  front_bank : 1'b0;

    logic [7:0]  fb_x;
    logic [6:0]  fb_y;
    logic [14:0] vga_fb_addr;
    logic [7:0]  vga_fb_byte0, vga_fb_byte1, vga_fb_byte;
    logic [7:0]  fb_rdata0, fb_rdata1;
    logic        vga_bank_q, cpu_bank_q;

    // 4x integer upscale: fb_x = h_cnt[9:2], fb_y = v_cnt[8:2]
    assign fb_x = h_cnt[9:2];
    assign fb_y = v_cnt[8:2];
    // y*160 + x = (y << 7) + (y << 5) + x (zero DSPs!)
    assign vga_fb_addr = (vo_s0 && fb_y < 7'd120 && fb_x < 8'd160)
                       ? (({8'b0, fb_y} << 7) + ({8'b0, fb_y} << 5) + {7'b0, fb_x})
                       : 15'd0;

    always_ff @(posedge clk) begin
        if (fb_we && !cpu_bank && fb_addr < 15'd19200)
            fb_mem0[fb_addr] <= fb_wdata;
        if (fb_we &&  cpu_bank && fb_addr < 15'd19200)
            fb_mem1[fb_addr] <= fb_wdata;
        fb_rdata0  <= (fb_addr < 15'd19200) ? fb_mem0[fb_addr] : 8'd0;
        fb_rdata1  <= (fb_addr < 15'd19200) ? fb_mem1[fb_addr] : 8'd0;
        cpu_bank_q <= cpu_bank;
    end
    assign fb_rdata = cpu_bank_q ? fb_rdata1 : fb_rdata0;

    always_ff @(posedge clk) begin
        vga_fb_byte0 <= fb_mem0[vga_fb_addr];
        vga_fb_byte1 <= fb_mem1[vga_fb_addr];
        vga_bank_q   <= vga_bank;
    end
    assign vga_fb_byte = vga_bank_q ? vga_fb_byte1 : vga_fb_byte0;

    // -------------------------------------------------------------------------
    // 256 x 12-bit Palette CLUT (initialized to RGB332->RGB444 default palette)
    // -------------------------------------------------------------------------
    (* ram_style = "distributed" *) logic [11:0] clut_mem [0:255];

    integer ci;
    initial begin
        for (ci = 0; ci < 256; ci = ci + 1) begin
            // Default RGB332 expansion to RGB444
            clut_mem[ci] = {
                {ci[7:5], ci[7]},
                {ci[4:2], ci[4]},
                {ci[1:0], ci[1:0]}
            };
        end
    end

    always @(posedge clk) begin
        if (clut_we) begin
            clut_mem[clut_addr] <= clut_wdata;
        end
    end

    // -------------------------------------------------------------------------
    // 80x4 ASCII HUD Text Buffer (320 bytes) + 8x8 Font ROM (1024 bytes)
    // Rows 0,1 -> v_cnt 0..15; Rows 2,3 -> v_cnt 464..479
    // -------------------------------------------------------------------------
    (* ram_style = "distributed" *) logic [7:0] hud_mem [0:319];
    integer hi;
    initial begin
        for (hi = 0; hi < 320; hi = hi + 1) hud_mem[hi] = 8'h20;
    end

    always @(posedge clk) begin
        if (hud_we && hud_addr < 9'd320) begin
            hud_mem[hud_addr] <= hud_wdata;
        end
        hud_rdata <= (hud_addr < 9'd320) ? hud_mem[hud_addr] : 8'h20;
    end

    (* rom_style = "distributed" *) logic [7:0] font_rom [0:1023];
    initial begin
        $readmemh(FONT_FILE, font_rom);
    end

    // Stage 0 HUD address decode
    logic       in_hud_s0;
    logic [1:0] hud_row_s0;
    logic [6:0] hud_col_s0;
    logic [8:0] hud_addr_s0;
    logic [2:0] font_y_s0;
    logic [2:0] font_x_s0;

    always_comb begin
        in_hud_s0  = 1'b0;
        hud_row_s0 = 2'd0;
        font_y_s0  = v_cnt[2:0];
        if (vo_s0 && v_cnt < 10'd16) begin
            in_hud_s0  = 1'b1;
            hud_row_s0 = v_cnt[3] ? 2'd1 : 2'd0;
        end else if (vo_s0 && v_cnt >= 10'd464 && v_cnt < 10'd480) begin
            in_hud_s0  = 1'b1;
            hud_row_s0 = v_cnt[3] ? 2'd3 : 2'd2;
            font_y_s0  = v_cnt[2:0];
        end
        hud_col_s0  = h_cnt[9:3]; // 0..79
        // row*80 + col = (row << 6) + (row << 4) + col
        hud_addr_s0 = ({7'b0, hud_row_s0} << 6) + ({7'b0, hud_row_s0} << 4) + {2'b0, hud_col_s0};
        font_x_s0   = h_cnt[2:0];
    end

    // Stage 1: BRAM outputs registered
    logic       hs_s1, vs_s1, vo_s1, in_hud_s1;
    logic [2:0] font_x_s1, font_y_s1;
    logic [7:0] hud_char_s1;

    always_ff @(posedge clk) begin
        if (rst) begin
            hs_s1       <= 1'b1;
            vs_s1       <= 1'b1;
            vo_s1       <= 1'b0;
            in_hud_s1   <= 1'b0;
            font_x_s1   <= 3'd0;
            font_y_s1   <= 3'd0;
            hud_char_s1 <= 8'h20;
        end else begin
            hs_s1       <= hs_s0;
            vs_s1       <= vs_s0;
            vo_s1       <= vo_s0;
            in_hud_s1   <= in_hud_s0;
            font_x_s1   <= font_x_s0;
            font_y_s1   <= font_y_s0;
            hud_char_s1 <= hud_mem[hud_addr_s0];
        end
    end

    // Stage 2: CLUT + Font ROM lookup -> Final VGA output
    logic [11:0] rgb_fb_s1;
    logic [7:0]  font_bits_s1;
    logic        font_px_s1;
    logic        hud_active_s1;

    assign rgb_fb_s1     = clut_mem[vga_fb_byte];
    assign font_bits_s1  = font_rom[{hud_char_s1[6:0], font_y_s1}];
    assign font_px_s1    = font_bits_s1[3'd7 - font_x_s1];
    assign hud_active_s1 = in_hud_s1 && (hud_char_s1 != 8'h00);

    always_ff @(posedge clk) begin
        if (rst) begin
            Hsync    <= 1'b1;
            Vsync    <= 1'b1;
            vgaRed   <= 4'h0;
            vgaGreen <= 4'h0;
            vgaBlue  <= 4'h0;
        end else begin
            Hsync <= hs_s1;
            Vsync <= vs_s1;
            if (!vo_s1) begin
                vgaRed   <= 4'h0;
                vgaGreen <= 4'h0;
                vgaBlue  <= 4'h0;
            end else if (hud_active_s1 && font_px_s1) begin
                // Crisp bright white HUD glyph
                vgaRed   <= 4'hF;
                vgaGreen <= 4'hF;
                vgaBlue  <= 4'hF;
            end else if (in_hud_s1 && (hud_char_s1 != 8'h20 && hud_char_s1 != 8'h00)) begin
                // Subtle translucent dark backing behind HUD text cells
                vgaRed   <= rgb_fb_s1[11:8] >> 2;
                vgaGreen <= rgb_fb_s1[7:4]  >> 2;
                vgaBlue  <= (rgb_fb_s1[3:0] >> 2) + 4'h1;
            end else if (in_hud_s1) begin
                // Dim strip behind empty HUD header/footer bars
                vgaRed   <= rgb_fb_s1[11:8] >> 1;
                vgaGreen <= rgb_fb_s1[7:4]  >> 1;
                vgaBlue  <= rgb_fb_s1[3:0]  >> 1;
            end else begin
                vgaRed   <= rgb_fb_s1[11:8];
                vgaGreen <= rgb_fb_s1[7:4];
                vgaBlue  <= rgb_fb_s1[3:0];
            end
        end
    end
endmodule

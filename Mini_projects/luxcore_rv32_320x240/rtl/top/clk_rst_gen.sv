`timescale 1ns / 1ps

// Clock & Power-On Reset Generator
// - Converts 100 MHz Basys 3 oscillator to a single 25.0 MHz system/pixel clock
// - Uses MMCME2_BASE + BUFG on FPGA, or /4 divider under SIM_BYPASS_MMCM
// - Holds synchronous reset active while unlocked and for 16 cycles after lock
module clk_rst_gen #(
    parameter bit SIM_BYPASS_MMCM = 1'b0
) (
    input  logic clk_in_100m,
    output logic clk_sys,
    output logic rst
);
    logic mmcm_locked;

`ifdef SIM_BYPASS_MMCM
    logic [1:0] div_q = 2'd0;
    always_ff @(posedge clk_in_100m) div_q <= div_q + 2'd1;
    assign clk_sys     = div_q[1];
    assign mmcm_locked = 1'b1;
`else
    generate
        if (SIM_BYPASS_MMCM) begin : g_sim_clk
            logic [1:0] div_q = 2'd0;
            always_ff @(posedge clk_in_100m) div_q <= div_q + 2'd1;
            assign clk_sys     = div_q[1];
            assign mmcm_locked = 1'b1;
        end else begin : g_mmcm
            logic clk_fb, clk_25_raw;
            MMCME2_BASE #(
                .CLKIN1_PERIOD   (10.0), // 100 MHz
                .CLKFBOUT_MULT_F (10.0), // VCO = 1000 MHz
                .CLKOUT0_DIVIDE_F(40.0), // 25.0 MHz exact
                .DIVCLK_DIVIDE   (1)
            ) u_mmcm (
                .CLKIN1   (clk_in_100m),
                .CLKFBIN  (clk_fb),
                .CLKFBOUT (clk_fb),
                .CLKOUT0  (clk_25_raw),
                .LOCKED   (mmcm_locked),
                .PWRDWN   (1'b0),
                .RST      (1'b0),
                .CLKFBOUTB(), .CLKOUT0B(), .CLKOUT1(), .CLKOUT1B(),
                .CLKOUT2(), .CLKOUT2B(), .CLKOUT3(), .CLKOUT3B(),
                .CLKOUT4(), .CLKOUT5(), .CLKOUT6()
            );
            BUFG u_bufg (.I(clk_25_raw), .O(clk_sys));
        end
    endgenerate
`endif

    // Automatic 16-cycle power-on reset (keeps BTNC free for firmware)
    logic [4:0] por_cnt = 5'd0;
    always_ff @(posedge clk_sys) begin
        if (!mmcm_locked)         por_cnt <= 5'd0;
        else if (por_cnt < 5'd16) por_cnt <= por_cnt + 5'd1;
    end
    assign rst = !mmcm_locked || (por_cnt < 5'd16);
endmodule

# MICRO PROJECT REPORT

---

## COVER PAGE

| Field | Details |
| :--- | :--- |
| **College** | **CVR COLLEGE OF ENGINEERING** *(An Autonomous Institution, Affiliated to JNTUH)* |
| **Heading** | **Micro Project Report** |
| **Project Title** | **Design and Layered SystemVerilog Verification of an 8-Bit 2×2 Matrix Multiplier** |
| **Laboratory** | **VLSI Design Verification using HVL** |
| **Name** | **Chittireddy Charishma** |
| **Roll Number** | **24B81A7709** |
| **Year & Semester** | **B.Tech 3rd Year, 1st Semester** |

---

## 1. Aim
To design a synchronous **8-bit 2×2 Matrix Multiplier** in SystemVerilog RTL and verify its functional correctness by developing a single-file **Layered SystemVerilog Testbench** consisting of an Interface, Transaction, Generator, Driver, Monitor, Scoreboard, and Environment using **AMD Xilinx Vivado Simulator (XSim)**.

---

## 2. Tool Used
- **Hardware Description & Verification Language:** SystemVerilog (IEEE Std 1800-2017)
- **Simulator / EDA Tool:** AMD Xilinx Vivado Simulator (`xvlog`, `xelab`, `xsim`) v2025.2
- **Platform:** Linux (64-bit)

---

## 3. Theory

### 3.1 8-Bit 2×2 Matrix Multiplication
Given two $2 \times 2$ matrices $A$ and $B$ of 8-bit unsigned elements (`[7:0]`):

$$A = \begin{bmatrix} a_{00} & a_{01} \\ a_{10} & a_{11} \end{bmatrix}, \quad B = \begin{bmatrix} b_{00} & b_{01} \\ b_{10} & b_{11} \end{bmatrix}$$

The product matrix $C = A \times B$ consists of four 16-bit elements (`[15:0]`) updated synchronously on every positive edge of the clock (`posedge clk`):

$$\begin{aligned}
c_{00} &= (a_{00} \times b_{00}) + (a_{01} \times b_{10}) \\
c_{01} &= (a_{00} \times b_{01}) + (a_{01} \times b_{11}) \\
c_{10} &= (a_{10} \times b_{00}) + (a_{11} \times b_{10}) \\
c_{11} &= (a_{10} \times b_{01}) + (a_{11} \times b_{11})
\end{aligned}$$

When synchronous active-high reset (`rst = 1`) is asserted, all output elements `c00`, `c01`, `c10`, and `c11` are cleared to `16'd0`.

### 3.2 Layered SystemVerilog Verification Architecture
The testbench is organized into modular verification layers within a single `.sv` file (`tb/tb_top.sv`):
1. **Interface (`mm_if`):** Bundles the clock (`clk`), reset (`rst`), 8-bit matrix input ports (`a00..a11`, `b00..b11`), and 16-bit matrix output ports (`c00..c11`).
2. **Transaction (`mm_transaction`):** Declares the randomized 8-bit matrix input fields (`rand bit [7:0]`) and 16-bit output fields (`logic [15:0]`).
3. **Generator (`mm_generator`):** Generates $N = 100$ randomized transactions and sends them to the driver through the `gen2drv` mailbox.
4. **Driver (`mm_driver`):** Fetches transactions from `gen2drv` and drives the DUT inputs via the virtual interface on the negative edge of the clock (`negedge clk`).
5. **Monitor (`mm_monitor`):** Samples the DUT inputs and computed outputs from the virtual interface after the positive edge of the clock (`posedge clk`) and forwards captured transactions to the scoreboard via the `mon2sb` mailbox.
6. **Scoreboard (`mm_scoreboard`):** Computes the expected matrix product for each transaction and compares it against the actual DUT output (`c00..c11`), logging PASS/FAIL status.
7. **Environment (`mm_environment`):** Instantiates and connects all testbench components and mailboxes, running them concurrently inside a `fork ... join` block.

---

## 4. Minimal Block Diagram

![Minimal Block Diagram of DUT and Layered Testbench](/home/hareeshwar/.gemini/antigravity/brain/b4703b72-7605-432a-82a6-619930a07b97/block_diagram.png)

---

## 5. Design Under Test (DUT) — `rtl/top.sv`

File: [top.sv](file:///home/hareeshwar/practice/system_verilog/Micro_Projects/Char/8_bit_matrix_multiplier/rtl/top.sv)

```systemverilog
`timescale 1ns/1ps

module matrix_multiplier_8bit
(
    input  logic        clk,
    input  logic        rst,
    input  logic [7:0]  a00, a01, a10, a11,
    input  logic [7:0]  b00, b01, b10, b11,
    output logic [15:0] c00, c01, c10, c11
);

    always_ff @(posedge clk)
    begin
        if (rst)
        begin
            c00 <= 16'd0;
            c01 <= 16'd0;
            c10 <= 16'd0;
            c11 <= 16'd0;
        end
        else
        begin
            c00 <= (a00 * b00) + (a01 * b10);
            c01 <= (a00 * b01) + (a01 * b11);
            c10 <= (a10 * b00) + (a11 * b10);
            c11 <= (a10 * b01) + (a11 * b11);
        end
    end

endmodule
```

---

## 6. Layered SystemVerilog Testbench — `tb/tb_top.sv`

File: [tb_top.sv](file:///home/hareeshwar/practice/system_verilog/Micro_Projects/Char/8_bit_matrix_multiplier/tb/tb_top.sv)

```systemverilog
`timescale 1ns/1ps

interface mm_if;

    logic        clk;
    logic        rst;
    logic [7:0]  a00, a01, a10, a11;
    logic [7:0]  b00, b01, b10, b11;
    logic [15:0] c00, c01, c10, c11;

endinterface


class mm_transaction;

    rand bit [7:0] a00, a01, a10, a11;
    rand bit [7:0] b00, b01, b10, b11;

    logic [15:0] c00, c01, c10, c11;

    constraint valid_range_c
    {
        a00 inside {[0:180]};
        a01 inside {[0:180]};
        a10 inside {[0:180]};
        a11 inside {[0:180]};
        b00 inside {[0:180]};
        b01 inside {[0:180]};
        b10 inside {[0:180]};
        b11 inside {[0:180]};
    }

endclass


class mm_generator;

    mailbox #(mm_transaction) gen2drv;
    int n;

    function new
    (
        mailbox #(mm_transaction) gen2drv,
        int n
    );

        this.gen2drv = gen2drv;
        this.n       = n;

    endfunction


    task run();

        mm_transaction tr;

        repeat(n)
        begin

            tr = new();

            if(!tr.randomize())
                $fatal(1, "Randomization failed");

            gen2drv.put(tr);

        end

    endtask

endclass


class mm_driver;

    virtual mm_if vif;

    mailbox #(mm_transaction) gen2drv;

    int n;

    function new
    (
        virtual mm_if vif,
        mailbox #(mm_transaction) gen2drv,
        int n
    );

        this.vif     = vif;
        this.gen2drv = gen2drv;
        this.n       = n;

    endfunction


    task run();

        mm_transaction tr;

        repeat(n)
        begin

            gen2drv.get(tr);

            @(negedge vif.clk);

            vif.a00 = tr.a00;
            vif.a01 = tr.a01;
            vif.a10 = tr.a10;
            vif.a11 = tr.a11;

            vif.b00 = tr.b00;
            vif.b01 = tr.b01;
            vif.b10 = tr.b10;
            vif.b11 = tr.b11;

        end

    endtask

endclass


class mm_monitor;

    virtual mm_if vif;

    mailbox #(mm_transaction) mon2sb;

    int n;

    function new
    (
        virtual mm_if vif,
        mailbox #(mm_transaction) mon2sb,
        int n
    );

        this.vif    = vif;
        this.mon2sb = mon2sb;
        this.n      = n;

    endfunction


    task run();

        mm_transaction tr;

        repeat(n)
        begin

            @(posedge vif.clk);

            #1;

            tr = new();

            tr.a00 = vif.a00;
            tr.a01 = vif.a01;
            tr.a10 = vif.a10;
            tr.a11 = vif.a11;

            tr.b00 = vif.b00;
            tr.b01 = vif.b01;
            tr.b10 = vif.b10;
            tr.b11 = vif.b11;

            tr.c00 = vif.c00;
            tr.c01 = vif.c01;
            tr.c10 = vif.c10;
            tr.c11 = vif.c11;

            mon2sb.put(tr);

        end

    endtask

endclass


class mm_scoreboard;

    mailbox #(mm_transaction) mon2sb;

    int n;
    int pass = 0;
    int fail = 0;


    function new
    (
        mailbox #(mm_transaction) mon2sb,
        int n
    );

        this.mon2sb = mon2sb;
        this.n      = n;

    endfunction


    task run();

        mm_transaction tr;

        logic [15:0] exp_c00, exp_c01, exp_c10, exp_c11;
        int tc_id = 0;

        repeat(n)
        begin

            mon2sb.get(tr);
            tc_id++;

            exp_c00 = (tr.a00 * tr.b00) + (tr.a01 * tr.b10);
            exp_c01 = (tr.a00 * tr.b01) + (tr.a01 * tr.b11);
            exp_c10 = (tr.a10 * tr.b00) + (tr.a11 * tr.b10);
            exp_c11 = (tr.a10 * tr.b01) + (tr.a11 * tr.b11);

            if((tr.c00 === exp_c00) &&
               (tr.c01 === exp_c01) &&
               (tr.c10 === exp_c10) &&
               (tr.c11 === exp_c11))
            begin

                pass++;

                if(tc_id <= 10)
                begin
                    $display(
                        "[TC #%02d PASS] A=[[%3d,%3d],[%3d,%3d]] B=[[%3d,%3d],[%3d,%3d]] | Exp C=[[%5d,%5d],[%5d,%5d]] | Act C=[[%5d,%5d],[%5d,%5d]]",
                        tc_id,
                        tr.a00, tr.a01, tr.a10, tr.a11,
                        tr.b00, tr.b01, tr.b10, tr.b11,
                        exp_c00, exp_c01, exp_c10, exp_c11,
                        tr.c00, tr.c01, tr.c10, tr.c11
                    );
                end

            end

            else
            begin

                fail++;

                $display(
                    "ERROR [TC #%02d]: A=[[%0d,%0d],[%0d,%0d]] B=[[%0d,%0d],[%0d,%0d]] Expected=[[%0d,%0d],[%0d,%0d]] Actual=[[%0d,%0d],[%0d,%0d]]",
                    tc_id,
                    tr.a00, tr.a01, tr.a10, tr.a11,
                    tr.b00, tr.b01, tr.b10, tr.b11,
                    exp_c00, exp_c01, exp_c10, exp_c11,
                    tr.c00, tr.c01, tr.c10, tr.c11
                );

            end

        end

    endtask

endclass


class mm_environment;

    virtual mm_if vif;

    mailbox #(mm_transaction) gen2drv;
    mailbox #(mm_transaction) mon2sb;

    mm_generator  gen;
    mm_driver     drv;
    mm_monitor    mon;
    mm_scoreboard sb;

    int n;


    function new
    (
        virtual mm_if vif,
        int n
    );

        this.vif = vif;
        this.n   = n;

        gen2drv = new();
        mon2sb  = new();

        gen = new(
            gen2drv,
            n
        );

        drv = new(
            vif,
            gen2drv,
            n
        );

        mon = new(
            vif,
            mon2sb,
            n
        );

        sb = new(
            mon2sb,
            n
        );

    endfunction


    task run();

        fork

            gen.run();
            drv.run();
            mon.run();
            sb.run();

        join

    endtask


    function void report();

        $display("");
        $display("==============================");
        $display("FINAL VERIFICATION REPORT");
        $display("TOTAL    = %0d", n);
        $display("PASS     = %0d", sb.pass);
        $display("FAIL     = %0d", sb.fail);
        $display("==============================");

    endfunction

endclass


module tb_top;

    parameter int N = 100;

    mm_if intf();


    matrix_multiplier_8bit dut
    (
        .clk (intf.clk),
        .rst (intf.rst),
        .a00 (intf.a00),
        .a01 (intf.a01),
        .a10 (intf.a10),
        .a11 (intf.a11),
        .b00 (intf.b00),
        .b01 (intf.b01),
        .b10 (intf.b10),
        .b11 (intf.b11),
        .c00 (intf.c00),
        .c01 (intf.c01),
        .c10 (intf.c10),
        .c11 (intf.c11)
    );


    mm_environment env;


    initial
    begin

        intf.clk = 0;

        forever #5
            intf.clk = ~intf.clk;

    end


    initial
    begin

        $dumpfile("waveform.vcd");
        $dumpvars(0, tb_top);

        intf.rst = 1;
        intf.a00 = 0; intf.a01 = 0; intf.a10 = 0; intf.a11 = 0;
        intf.b00 = 0; intf.b01 = 0; intf.b10 = 0; intf.b11 = 0;

        repeat(2)
            @(posedge intf.clk);

        #1;

        intf.rst = 0;

        env = new(
            intf,
            N
        );

        env.run();

        env.report();

        #10;
        $finish;

    end

endmodule
```

---

## 7. Waveform

![Vivado XSim Simulation Waveform](/home/hareeshwar/.gemini/antigravity/brain/b4703b72-7605-432a-82a6-619930a07b97/waveform.png)

---

## 8. Console Output & Testcases

```text
====================================
 8-Bit Matrix Multiplier Simulation
====================================

[1/3] Compiling...
INFO: [VRFC 10-2263] Analyzing SystemVerilog file "../rtl/top.sv" into library work
INFO: [VRFC 10-311] analyzing module matrix_multiplier_8bit
INFO: [VRFC 10-2263] Analyzing SystemVerilog file "../tb/tb_top.sv" into library work
INFO: [VRFC 10-311] analyzing module tb_top

[2/3] Elaborating...
Vivado Simulator v2025.2
Built simulation snapshot sim

[3/3] Running Simulation...
Time resolution is 1 ps
run -all
[TC #01 PASS] A=[[121,173],[ 38, 30]] B=[[119,  9],[ 12, 44]] | Exp C=[[16475, 8701],[ 4882, 1662]] | Act C=[[16475, 8701],[ 4882, 1662]]
[TC #02 PASS] A=[[ 96, 17],[ 21,140]] B=[[  0, 88],[  6, 59]] | Exp C=[[  102, 9451],[  840,10108]] | Act C=[[  102, 9451],[  840,10108]]
[TC #03 PASS] A=[[173,152],[ 34, 82]] B=[[ 33,113],[138,116]] | Exp C=[[26685,37181],[12438,13354]] | Act C=[[26685,37181],[12438,13354]]
[TC #04 PASS] A=[[178,143],[ 87, 35]] B=[[ 50, 88],[ 27,154]] | Exp C=[[12761,37686],[ 5295,13046]] | Act C=[[12761,37686],[ 5295,13046]]
[TC #05 PASS] A=[[132,115],[ 49,173]] B=[[ 80,108],[176,166]] | Exp C=[[30800,33346],[34368,34010]] | Act C=[[30800,33346],[34368,34010]]
[TC #06 PASS] A=[[118,113],[ 38, 66]] B=[[  2,159],[ 80,163]] | Exp C=[[ 9276,37181],[ 5356,16800]] | Act C=[[ 9276,37181],[ 5356,16800]]
[TC #07 PASS] A=[[ 91, 48],[100,148]] B=[[149, 54],[129, 86]] | Exp C=[[19751, 9042],[33992,18128]] | Act C=[[19751, 9042],[33992,18128]]
[TC #08 PASS] A=[[ 72, 79],[ 99,167]] B=[[ 55, 44],[131, 55]] | Exp C=[[14309, 7513],[27322,13541]] | Act C=[[14309, 7513],[27322,13541]]
[TC #09 PASS] A=[[101, 26],[ 89,116]] B=[[173,  8],[  9,100]] | Exp C=[[17707, 3408],[16441,12312]] | Act C=[[17707, 3408],[16441,12312]]
[TC #10 PASS] A=[[121, 89],[  1, 49]] B=[[107,153],[140,142]] | Exp C=[[25407,31151],[ 6967, 7111]] | Act C=[[25407,31151],[ 6967, 7111]]

==============================
FINAL VERIFICATION REPORT
TOTAL    = 100
PASS     = 100
FAIL     = 0
==============================
$finish called at time : 1026 ns
====================================
 Simulation Finished Successfully
====================================
```

---

## 9. Result
The synchronous **8-bit 2×2 Matrix Multiplier** was designed in SystemVerilog RTL and verified using a single-file layered SystemVerilog testbench in **AMD Xilinx Vivado v2025.2**. All **100 randomized testcases passed (`PASS = 100`, `FAIL = 0`)**.

`timescale 1ns/1ps

module tb_gf_mul_8bit;

    logic [7:0] a;
    logic [7:0] b;
    logic [7:0] prod;

    gf_mul_8bit dut (
        .a(a),
        .b(b),
        .prod(prod)
    );

    initial begin

        // Test 7D × 7D
        a = 8'h7D;
        b = 8'h7D;

        #10;

        $display("a = %h, b = %h, prod = %h", a, b, prod);

        if (prod == 8'h8D)
            $display("PASS");
        else
            $display("FAIL: expected 8D");

        $finish;
    end

endmodule
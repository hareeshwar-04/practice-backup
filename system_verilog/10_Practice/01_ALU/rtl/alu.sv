module alu #(
    parameter WIDTH = 8
)(
    input  logic                 clk,
    input  logic                 rst,

    input  logic [WIDTH-1:0]     a,
    input  logic [WIDTH-1:0]     b,
    input  logic [2:0]           opcode,

    output logic [WIDTH-1:0]     result,
    output logic                 carry,
    output logic                 zero , valid
);

    logic [WIDTH:0] temp;

    always_ff @(posedge clk) begin
        if (rst) begin
            result <= '0;
            carry  <= 0;
            zero   <= 1;
            valid <= 0;
        end
        else begin
            temp = '0;
            valid <= 1;
            case (opcode)

                // ADD
                3'b000: begin
                        temp = a + b;
                    result <= temp[WIDTH-1:0];
                    carry  <= temp[WIDTH];
                    zero   <= (temp[WIDTH-1:0] == 0);
                end

                // SUB
                3'b001: begin
                    temp = a - b;
                    result <= temp[WIDTH-1:0];
                    carry  <= temp[WIDTH];
                    zero   <= (temp[WIDTH-1:0] == 0);
                end

                // AND
                3'b010: begin
                    result <= a & b;
                    carry  <= 0;
                    zero   <= ((a & b) == 0);
                end

                // OR
                3'b011: begin
                    result <= a | b;
                    carry  <= 0;
                    zero   <= ((a | b) == 0);
                end

                // XOR
                3'b100: begin
                    result <= a ^ b;
                    carry  <= 0;
                    zero   <= ((a ^ b) == 0);
                end

                // MUL (lower WIDTH bits only)
                3'b101: begin
                    result <= a * b;
                    carry  <= 0;
                    zero   <= ((a * b) == 0);
                end

                // NOT A
                3'b110: begin
                    result <= ~a;
                    carry  <= 0;
                    zero   <= ((~a) == 0);
                end

                // Invalid opcode
                default: begin
                    result <= '0;
                    carry  <= 0;
                    zero   <= 1;
                end

            endcase
        end
    end

endmodule

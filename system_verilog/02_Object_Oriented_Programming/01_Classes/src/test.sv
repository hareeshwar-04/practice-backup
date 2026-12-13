module tb;

    bit [2:0] opcode;

    covergroup alu_cov;

        coverpoint opcode {
            bins ADD = {0};
            bins SUB = {1};
            bins MUL = {2};
            illegal_bins INVALID = default;
        }

    endgroup

    alu_cov cov = new();

    initial begin
        opcode = 0; cov.sample();
        opcode = 1; cov.sample();
        
          // Illegal
    end

endmodule
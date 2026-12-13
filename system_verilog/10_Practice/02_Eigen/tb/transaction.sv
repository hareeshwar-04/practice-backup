`include "tb_pkg.sv"

class transaction;

    bit                                reset;
    bit                                in_valid;
    rand bit signed [PARALLEL_MACS-1:0][9:0]  centred_pixels; // 2D packed slice format
    rand bit signed [PARALLEL_MACS-1:0][15:0] weights;       // 2D packed slice format
    logic signed [ACC_WIDTH-1:0]        acc [EIGEN_FACES]; // Unpacked logic array to match interface
    bit                                out_valid;

    int ID;

  
  function void display(string tag);

    $display("[%0s][ID=%0d] reset=%0d in_valid=%0d out_valid=%0d \n",
             tag, ID, reset, in_valid, out_valid);

    $display("  pixels = %p", centred_pixels);
    $display("  weights = %p ", weights);
    

endfunction

    function bit compare(transaction tr);
        bit result = 1;

        if (out_valid !== tr.out_valid) begin
            $display("[COMPARE][%0d] out_valid mismatch: EXP=%0d ACT=%0d", ID, out_valid, tr.out_valid);
            result = 0;
        end

        for (int i = 0; i < EIGEN_FACES; i++) begin
            if (acc[i] !== tr.acc[i]) begin
                $display("[COMPARE][%0d] acc[%0d] mismatch: EXP=%0d ACT=%0d", ID, i, acc[i], tr.acc[i]);
                result = 0;
            end
        end

        return result;
    endfunction
endclass

function logic [7:0] af_trans (input logic [7:0] i_byte);

    af_trans = i_byte ^ rotl (i_byte , 1) ^ rotl (i_byte , 2) ^ 
                rotl (i_byte , 3) ^ rotl (i_byte , 3) ^ (8'h63) ;

endfunction

function logic [7:0] rotl (input logic [7:0] r_byte , input int n);

    return (r_byte << n) | (r_byte >> ( 8 - n )) ;

endfunction

module sbox (
    input logic clk ,rst , valid ,
    input logic [ 7: 0 ] ip_byte ,
    output logic [ 7:0] op_byte ,
    output logic ready
 );
    logic [7:0] s_out [3:0] [3:0] ;
    logic [3:0] count; //use 3:2 for row and 1:0 for columns (its trick)
    logic inv_ready; //for inverse module output ready
    logic [7:0] inv_out; // for inverse holding
    gf_inverse a1 ( clk , rst , valid , ip_byte , inv_out ,  inv_ready);

    always @(posedge clk or posedge rst)
        begin
            if(rst) begin
                op_byte <= '0;
                count <= '0;
            end 
            else begin
                if (inv_ready) begin
                    
                    s_out [count[3:2]] [count [1:0]] <= af_trans(inv_out);

                end
        end
    end

endmodule
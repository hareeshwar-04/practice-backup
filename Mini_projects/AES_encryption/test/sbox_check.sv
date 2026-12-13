function logic [7:0] af_trans (input logic [7:0] i_byte);

    af_trans = i_byte ^ rotl (i_byte , 1) ^ rotl (i_byte , 2) ^ 
                rotl (i_byte , 3) ^ rotl (i_byte , 3) ^ (8'h63) ;

endfunction

function logic [7:0] rotl (input logic [7:0] r_byte , input int n);

    return (r_byte << n) | (r_byte >> ( 8 - n )) ;

endfunction




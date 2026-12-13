function automatic logic [7:0] xtime (input logic [7:0] a);

if (a[7]) 
    return ({a[6:0], 1'b0} ^ 8'h1b) ; // left shift + xor , error free , a left shift would give width mismatch warning
else
    return ({a[6:0] , 1'b0});

endfunction


//VERIFIED

module gf_mul_8bit(
    input logic [7:0] a , b ,
    output logic [7:0] prod
);

logic [7:0] a_xtime [0 : 7] ;


always_comb begin
    a_xtime  = '{default: 8'b0};
    a_xtime [0] = a;
    prod = 8'b0;
        

        for(int i = 1 ; i <= 7 ; i = i + 1)
            
            a_xtime [i] = xtime (a_xtime[i-1]); // finding xtime of all all till x^7
       
        for( int j = 0 ; j <= 7 ; j = j+1 ) begin

            if (b[j]) begin //if coeffecient is continue to adding
                prod = prod ^ a_xtime [j]; //add only the existing polynomial terms from b
            end
          
        end

end

endmodule
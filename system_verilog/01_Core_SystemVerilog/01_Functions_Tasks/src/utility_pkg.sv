package utility_pkg;


function int popcount (input logic [7:0] data);

    int count;
    count = 0;
    foreach (data[i]) begin
        
        if(data[i]) count ++;
        

    end
    return count;
endfunction



    
endpackage
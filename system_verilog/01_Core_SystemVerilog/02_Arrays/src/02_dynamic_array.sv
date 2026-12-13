module dynamic_array;

logic [7:0] arr[];


task automatic resize (ref logic [7:0] tarr [] ,input int new_size);


logic [7:0] temp[];
int size;
size = tarr.size();
temp = new[size];
for ( int i = 0 ; i < size ; i ++) begin
    temp[i] = tarr[i];
end

tarr = new [new_size];

for ( int i = 0 ; i < size ; i ++) begin
    tarr[i] = temp[i] ;
end
for ( int i = size ; i < new_size ; i ++) begin
    tarr[i] =$urandom_range (255 , 0) ;
end

endtask



initial begin
    arr = new[5];
    for (int i = 0 ; i < arr.size(); i++) begin
        arr [ i ] = $urandom_range (255 , 0);
    end
    foreach (arr[i]) begin
        $display ("%0d" , arr[i]);
    end
    $display("--------------------------");
    resize ( arr , 10);
    foreach (arr[i]) begin
        $display ("%0d" , arr[i]);
    end
end
endmodule
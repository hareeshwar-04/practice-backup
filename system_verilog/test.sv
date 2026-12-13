module test;

int arr[5];

initial begin 
    foreach(arr[i]) begin

        arr[i] = i * 10;
        $display("arr[%0d] = %0d" , i , arr[i]);
    end
    $finish ;
end
endmodule
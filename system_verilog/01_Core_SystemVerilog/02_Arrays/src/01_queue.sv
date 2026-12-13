module queue;

logic [7:0] q [$];

initial begin

repeat(10) begin
    q.push_back (8'($urandom_range(255,0)));
end
foreach (q[i]) begin
    $display("%0d" , q[i]);
end
end



endmodule
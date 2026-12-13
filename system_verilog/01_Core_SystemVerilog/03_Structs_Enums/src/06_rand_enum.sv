module rand_enum;

typedef enum logic [2:0] {
    IDLE,
    FETCH,
    DECODE,
    EXECUTE,
    WB
} cpu_stages;

class dma_controller_cls;
    randc cpu_stages state;
endclass

initial begin
    dma_controller_cls dma_obj;
    dma_obj = new();

    dma_obj.state = dma_obj.state.first();
    do begin
        
        $display ("%s" , dma_obj.state.name());
        dma_obj.state = dma_obj.state.next();
    end while (dma_obj.state != dma_obj.state.first());
$display ("--------------------------------");
 
repeat (10) begin
    dma_obj.randomize();
    $display ("%s" , dma_obj.state);
end
end
    


endmodule
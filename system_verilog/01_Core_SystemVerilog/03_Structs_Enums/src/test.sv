module dma_fsm_tb;

  typedef enum logic [2:0] {
    IDLE       = 3'b000,
    READ_DDR   = 3'b001,
    STREAM_OUT = 3'b010,
    WAIT_RESP  = 3'b011,
    ERROR      = 3'b100
  } dma_state_e;

  class standard_rand_c;
    rand dma_state_e state;
  endclass

  class cyclic_rand_c;
    randc dma_state_e state;
  endclass

  initial begin
    dma_state_e current_state;
    standard_rand_c std_obj = new();
    cyclic_rand_c   cyc_obj = new();

    $display("--- 5. Enum Traversal ---");
    current_state = current_state.first(); 
    
    do begin
      $display("State Value: %0d | State Name: %s", current_state, current_state.name());
      current_state = current_state.next();
    end while (current_state != current_state.first()); 

    $display("\n--------------------------------------------------");

    $display("--- 6A. Standard Randomization (10 Times) ---");
    repeat (10) begin
      if (std_obj.randomize()) begin
        $display("Random State: %s", std_obj.state.name());
      end
    end

    $display("\n--------------------------------------------------");

    $display("--- 6B. Cyclic Randomization (randc) (10 Times) ---");
    repeat (10) begin
      if (cyc_obj.randomize()) begin
        $display("Cyclic Random State: %s", cyc_obj.state.name());
      end
    end
  end

endmodule
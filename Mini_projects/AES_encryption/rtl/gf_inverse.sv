
module gf_inverse (
    input  logic       clk,
    input  logic       rst,

    // Input channel (Upstream -> gf_inverse)
    input  logic [7:0] a,
    input  logic       in_valid,
    output logic       in_ready,

    // Output channel (gf_inverse -> Downstream)
    output logic [7:0] out_inv,
    output logic       out_valid,
    input  logic       out_ready
);
logic [7:0] a_reg;
logic [7:0] acc_reg , current_power_wire , current_acc_wire;
logic active;
logic [3:0] counter;
logic start;

assign in_ready = ~active && out_ready;
assign start = in_valid & in_ready ;
assign out_inv = acc_reg;

gf_mul_8bit mul1 (a_reg , a_reg , current_power_wire); // produces squares , a^2 , a^4 each cycle
gf_mul_8bit mul2 (current_power_wire, acc_reg , current_acc_wire); // multiplies that into the accumulator in the next cycle

always_ff @(posedge clk) begin

    if(rst) begin

        acc_reg <= 8'd1;
        active <=1'd0;
        counter <= 3'd0;
        a_reg <= 0;
         out_valid <= 0;

    end

    else if (start) begin //first state in fsm , if input is in_valid and output in_ready is i i.e alin_ready done with the previous calculation 
        
        active <= 1; // state trasnition , makes in_ready 0 , also start 0
        a_reg <= a; //load a into a_reg which acts as the input for the multiplier
        counter <= 3'd0; //count until 7 sqaures
        acc_reg <= 8'd1; //initialisation of acc to 1
        out_valid <= 0;
    end
    else if(active) begin

        acc_reg <= current_acc_wire; //needs one extra cycle hence stays until active is high , assigns until the 8th cycle
       
       if (counter == 6) begin
           
            active <= 0;
            out_valid <= 1;

       end

       else begin
            
            a_reg <= current_power_wire ; //updates with a^128 after 7 cycles
            counter <= counter + 1;
            out_valid <= 0;

       end
    end
    
    else 
end

endmodule



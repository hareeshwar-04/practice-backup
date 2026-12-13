
//VERIFIED

module gf_inverse(
    input clk , rst , valid ,
    input [7:0] a ,
    output [7:0] a_inv,
    output ready
);
logic [7:0] a_reg;
logic [7:0] acc_reg , current_power_wire , current_acc_wire;
logic active;
logic [3:0] counter;
logic start;

assign ready = ~active;
assign start = valid & ready ;
assign a_inv = acc_reg;

gf_mul_8bit mul1 (a_reg , a_reg , current_power_wire); // produces squares , a^2 , a^4 each cycle
gf_mul_8bit mul2 (current_power_wire, acc_reg , current_acc_wire); // multiplies that into the accumulator in the next cycle

always_ff @(posedge clk) begin

    if(rst) begin

        acc_reg <= 8'd1;
        active <=1'd0;
        counter <= 3'd0;
        a_reg <= 0;

    end

    else if (start) begin //first state in fsm , if input is valid and output ready is i i.e already done with the previous calculation 
        
        active <= 1; // state trasnition , makes ready 0 , also start 0
        a_reg <= a; //load a into a_reg which acts as the input for the multiplier
        counter <= 3'd0; //count until 7 sqaures
        acc_reg <= 8'd1; //initialisation of acc to 1

    end
    else if(active) begin

        acc_reg <= current_acc_wire; //needs one extra cycle hence stays until active is high , assigns until the 8th cycle
       
       if (counter == 6) begin
           
            active <= 0;

       end

       else begin
            
            a_reg <= current_power_wire ; //updates with a^128 after 7 cycles
            counter <= counter + 1;

       end
    end
    
end

endmodule



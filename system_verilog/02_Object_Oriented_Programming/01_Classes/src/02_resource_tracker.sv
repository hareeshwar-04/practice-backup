class ResourceTracker;

    int available_credits;
    function void allocate_credit(int amount);

        if(amount >= 0) begin
            available_credits = amount;
        end
        else  begin
            $display("Give valid number of credits ");
        end
    endfunction

    function void free_credit(int amount);
        if(amount >0) begin
            if(amount > available_credits) begin
                $display("Specified amount of credits not available ");
                $display("MAX Available credits = %0d " , available_credits);
            end
            else begin
                available_credits = available_credits - amount;
                $display(" %0d credits have been succesfully used",amount);
                $display("MAX Available credits = %0d " , available_credits);
            end
        end
        else begin
            $display("ENTER POSTIVE NUMBER OF CREDITS ONLY ");
        end
    endfunction

endclass

module resource_tracker;

ResourceTracker credits;
initial begin
    credits = new();
    credits.allocate_credit(30);
    credits.free_credit(50);
end

endmodule

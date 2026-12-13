class UniqueID;

        rand int ID [8];
        constraint ID_c {
            foreach(ID[i]) 
                ID[i] <= 7 && ID[i] >= 0;
                unique{ID};
            
        }
  
        function void display();
        foreach (this.ID[i])
            $display("ID = %0d", ID[i]);
            
        endfunction

endclass

module tb;
initial begin
UniqueID tr;


    tr = new();
    tr.randomize();
    $display ("-----------------");
    tr.display;

end

endmodule
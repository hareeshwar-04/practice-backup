module byte_converter;

typedef struct packed {
    logic [7:0] b0;
    logic [7:0] b1;
    logic [7:0] b2;
    logic [7:0] b3;

}byte_div;

typedef union packed {
    logic [31:0] raw_data;
    byte_div bytes;
}byte_converter_u;

byte_converter_u data;
initial begin
    
    data.raw_data = 32'hF564465F;
    $display ("%b", data.raw_data);
    $display ("%b%b%b%b", data.bytes.b0,data.bytes.b1,data.bytes.b2,data.bytes.b3)
end

endmodule 
class packet;

    rand bit [31:0] addr;
    rand bit [31:0] data;
    rand bit write;
virtual function void display();
    $display ("%0d %0d %0b", addr , data ,write);
endfunction


endclass
class EthernetPacket extends packet;
    rand bit [31:0] MAC_addr;
    function void display ();
        $display ("%0d \n %0d \n %0b \n %0d", addr , data ,write, MAC_addr);
    endfunction

endclass

class IPPacket extends EthernetPacket;
    rand bit [31:0] IP;

    function void display ();
        $display ("%0d \n %0d \n %0b \n %0d \n %0d", addr , data ,write, MAC_addr , IP);
    endfunction
endclass

module tb;

    packet p;
    EthernetPacket eth;
    IPPacket ip;

    initial begin

        
        eth = new();
        ip  = new();

       
        eth.addr     = 32'd100;
        eth.data     = 32'd200;
        eth.write    = 1;
        eth.MAC_addr = 32'hAABBCCDD;

        ip.addr      = 32'd300;
        ip.data      = 32'd400;
        ip.write     = 0;
        ip.MAC_addr  = 32'h11223344;
        ip.IP        = 32'hC0A80101;   

        
        p = eth;
        $display("----- Ethernet Packet -----");
        p.display();

        
        p = ip;
        $display("\n----- IP Packet -----");
        p.display();

    end

endmodule
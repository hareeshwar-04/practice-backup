`include "01_packet_inher.sv"

module tb;

packet mypacket[2];
EthernetPacket eth;
IPPacket ip;

initial begin
eth=new();
ip = new();

mypacket[0] = eth;
mypacket[1] = ip;

eth.addr     = 32'd100;
        eth.data     = 32'd200;
        eth.write    = 1;
        eth.MAC_addr = 32'hAABBCCDD;

        ip.addr      = 32'd300;
        ip.data      = 32'd400;
        ip.write     = 0;
        ip.MAC_addr  = 32'h11223344;
        ip.IP        = 32'hC0A80101;   
foreach (mypacket[i]) begin
    mypacket[i].display();
end

end
endmodule

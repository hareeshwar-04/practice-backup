class AxiTransaction;

    bit [31:0] addr;
    bit [31:0] data;
    bit        write;
    static int count = 0;
    int id;
    function new();
        
        count ++;
        id=count;
    endfunction
endclass


class MemoryTransaction;

    bit [31:0] addr;
    bit [31:0] data;
    bit        write;

endclass


class Scoreboard #(type T = AxiTransaction);

    function bit compare(T expected, T actual);

        return (expected.addr  == actual.addr  &&
                expected.data  == actual.data  &&
                expected.write == actual.write);

    endfunction

endclass

class ConfigManager;

static ConfigManager cfg;

endclass
module tb;

    Scoreboard #(AxiTransaction)    axi_sb;
    Scoreboard #(MemoryTransaction) mem_sb;

    AxiTransaction    axi_exp, axi_act;
    MemoryTransaction mem_exp, mem_act;

    initial begin

        axi_sb = new();
        mem_sb = new();

        axi_exp = new();
        axi_act = new();

        mem_exp = new();
        mem_act = new();

        axi_exp.addr  = 32'h1000;
        axi_exp.data  = 32'hAAAA;
        axi_exp.write = 1;

        axi_act.addr  = 32'h1000;
        axi_act.data  = 32'hAAAA;
        axi_act.write = 1;

        mem_exp.addr  = 32'h2000;
        mem_exp.data  = 32'h5555;
        mem_exp.write = 0;

        mem_act.addr  = 32'h2000;
        mem_act.data  = 32'h5555;
        mem_act.write = 0;

        $display("AXI Compare    : %0d", axi_sb.compare(axi_exp, axi_act));
        $display("Memory Compare : %0d", mem_sb.compare(mem_exp, mem_act));
        $display ("ID - %0d",axi_exp.id);
        $display ("ID - %0d",axi_act.id);


    end

endmodule

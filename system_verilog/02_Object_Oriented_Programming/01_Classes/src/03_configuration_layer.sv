class ConfigLayer;
int port_id ,
    width,
    height;
endclass

class LayerManager;
    ConfigLayer layer_list [string];

    function void add_layer(string l_name , int port_id, int width , int height);
        ConfigLayer obj;
        obj = new;
        obj.port_id = port_id;
        obj.width = width;
        obj.height = height;
        layer_list [l_name] = obj;
    endfunction
    
    function void search_layer (string l_name) ;
        foreach(layer_list [i]) begin
            if (i == l_name) begin
                $display("Layer Found");
                $display ("Port_id = %0d | Width = %0d | Height = %0d", 
                            layer_list[i].port_id,layer_list[i].width , 
                            layer_list[i].height);
            end
        end
        
endfunction
endclass
module config_layer;
    LayerManager layers;
    initial  begin
        layers = new();
        layers.add_layer ("usb", 4566 ,  76 , 99);
        layers.add_layer ("hdmi", 9066 ,  16 , 69);
        layers.add_layer ("aux", 8966 ,  66 , 59);
        layers.search_layer ("aux");
        layers.search_layer ("hdmi");
        layers.search_layer ("usb");
    end
endmodule

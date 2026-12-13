class Address;

    string city;

    function Address deep_copy();
        Address a = new();
        a.city = this.city;
        return a;
    endfunction

endclass


class Person;

    string name;
    Address addr;

    function Person shallow_copy();

        Person p = new();

        p.name = this.name;
        p.addr = this.addr;

        return p;

    endfunction

    function Person deep_copy();

        Person p = new();

        p.name = this.name;

        p.addr = new();
        p.addr.city = this.addr.city;

        return p;

    endfunction

endclass


module tb;

    Person original;
    Person shallow;
    Person deep;

    initial begin

        original = new();
        original.name = "Hareesh";

        original.addr = new();
        original.addr.city = "Hyderabad";

        shallow = original.shallow_copy();
        deep    = original.deep_copy();

        $display("================================================");
        $display("BEFORE MODIFICATION");
        $display("================================================");

        $display("Original : %s, %s", original.name, original.addr.city);
        $display("Shallow  : %s, %s", shallow.name, shallow.addr.city);
        $display("Deep     : %s, %s", deep.name, deep.addr.city);

        shallow.addr.city = "Bangalore";
        shallow.name      = "Shallow";

        deep.addr.city    = "Chennai";
        deep.name         = "Deep";

        $display("\n================================================");
        $display("AFTER MODIFICATION");
        $display("================================================");

        $display("Original : %s, %s", original.name, original.addr.city);
        $display("Shallow  : %s, %s", shallow.name, shallow.addr.city);
        $display("Deep     : %s, %s", deep.name, deep.addr.city);

    end

endmodule
module test;
  int darr[];
  int size;
  int elements[$];

  initial begin
    size = $urandom_range(1, 20);
    darr = new[size];
    foreach (darr[i]) begin
      darr[i] = $urandom_range(0, 100);
    end

    elements = darr.find(x) with (x > 30);

    foreach (elements[i]) begin
      $display("%0d", elements[i]);
    end
  end
endmodule
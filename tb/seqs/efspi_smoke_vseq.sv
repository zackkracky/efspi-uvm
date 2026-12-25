// efspi_smoke_vseq: a few bytes in every mode, in both directions
class efspi_smoke_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_smoke_vseq)

  function new(string name = "efspi_smoke_vseq");
    super.new(name);
  endfunction

  virtual task body();
    bit [7:0] first[4] = '{8'hA5, 8'h00, 8'hFF, 8'h01};
    for (int unsigned mode = 0; mode < 4; mode++) begin
      configure(2'(mode), 8'd4, 1'b1);
      foreach (first[i]) begin
        send(first[i]);
        rx_due++;
      end
      drain();
    end
  endtask
endclass

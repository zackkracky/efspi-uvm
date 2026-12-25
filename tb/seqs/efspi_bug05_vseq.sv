// efspi_bug05_vseq: traffic at PR = 2 and 3 with receive on
class efspi_bug05_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_bug05_vseq)

  function new(string name = "efspi_bug05_vseq");
    super.new(name);
  endfunction

  virtual task body();
    for (int unsigned mode = 0; mode < 4; mode++)
      for (int unsigned speed = 2; speed < 4; speed++) begin
        configure(2'(mode), 8'(speed), 1'b1);
        repeat (4) send(pattern());
        rx_due = 4;
        drain();
      end
  endtask
endclass

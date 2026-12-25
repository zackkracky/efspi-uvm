// efspi_bug06_vseq: the first byte after reset, without the settling wait of configure()
class efspi_bug06_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_bug06_vseq)

  function new(string name = "efspi_bug06_vseq");
    super.new(name);
  endfunction

  virtual task body();
    pr = 8'd4;
    wr(ral.GCLK, 1);
    wr(ral.PR, 64'(pr));
    wr(ral.CTRL, SS | EN);                           // mode 0 is the reset value of CFG
    wr(ral.TXDATA, 'hA5);
    clocks(600);
  endtask
endclass

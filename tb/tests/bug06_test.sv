// bug06_test: BUG-06, SCK idles high after reset, so the first byte is misframed in mode 0
class bug06_test extends bug_base_test;
  `uvm_component_utils(bug06_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    required    = "SPI_IDLE";
    catcher.ids = '{"SPI_IDLE", "SPI_HOLD", "SPI_PARTIAL", "SB_MOSI", "SB_SCK", "SB_RXDATA", "SB_LEFT"};
  endfunction

  virtual task body();
    efspi_bug06_vseq vseq = efspi_bug06_vseq::type_id::create("vseq");
    vseq.start(env.vsqr);
  endtask
endclass

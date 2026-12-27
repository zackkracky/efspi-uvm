// bug05_test: BUG-05, received bytes are one bit late at PR = 2 and 3
class bug05_test extends bug_base_test;
  `uvm_component_utils(bug05_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    required    = "SB_RXLATE";
    catcher.ids = '{"SB_RXLATE"};                         // any other wrong value still fails
  endfunction

  virtual task body();
    efspi_bug05_vseq vseq = efspi_bug05_vseq::type_id::create("vseq");
    vseq.start(env.vsqr);
  endtask
endclass

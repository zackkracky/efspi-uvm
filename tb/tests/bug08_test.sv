// bug08_test: BUG-08, a byte is lost when RXDATA is read empty in the clock it arrives
//
// The model cannot predict a read that races the arrival, so the sequence judges the outcome itself.
class bug08_test extends efspi_base_test;
  `uvm_component_utils(bug08_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void configure_env();
    cfg.has_scoreboard = 1'b0;
  endfunction

  virtual task body();
    efspi_bug08_vseq vseq = efspi_bug08_vseq::type_id::create("vseq");
    vseq.start(env.vsqr);
    if (vseq.n_lost != 0)
      `uvm_info("KNOWNBUG", $sformatf("%0d bytes lost in %0d read offsets, as documented",
                                      vseq.n_lost, vseq.n_offsets), UVM_LOW)
    else `uvm_error("BUGGONE", $sformatf("no byte lost in %0d read offsets", vseq.n_offsets))
  endtask
endclass

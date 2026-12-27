// addr_test: writes next to every register must change nothing (VPLAN REG-05)
class addr_test extends efspi_vseq_test #(efspi_addr_vseq);
  `uvm_component_utils(addr_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass

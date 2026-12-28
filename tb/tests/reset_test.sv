// reset_test: reset while bytes are moving (VPLAN RST-01)
class reset_test extends efspi_vseq_test #(efspi_reset_vseq);
  `uvm_component_utils(reset_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass

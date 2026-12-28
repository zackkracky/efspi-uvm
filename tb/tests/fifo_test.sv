// fifo_test: levels, thresholds, overflow and flush (VPLAN FIFO-01 to FIFO-03)
class fifo_test extends efspi_vseq_test #(efspi_fifo_vseq);
  `uvm_component_utils(fifo_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass

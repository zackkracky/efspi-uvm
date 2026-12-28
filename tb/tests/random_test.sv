// random_test: random set-ups and traffic (all SPI, FIFO and IRQ rows)
class random_test extends efspi_vseq_test #(efspi_random_vseq);
  `uvm_component_utils(random_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass

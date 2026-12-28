// irq_test: every interrupt flag (VPLAN IRQ-01, IRQ-02)
class irq_test extends efspi_vseq_test #(efspi_irq_vseq);
  `uvm_component_utils(irq_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass

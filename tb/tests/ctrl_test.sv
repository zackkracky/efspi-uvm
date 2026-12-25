// ctrl_test: CTRL, GCLK and PR (VPLAN REG-03, REG-04, SPI-03)
class ctrl_test extends efspi_vseq_test #(efspi_ctrl_vseq);
  `uvm_component_utils(ctrl_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass

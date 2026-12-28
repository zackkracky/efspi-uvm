// smoke_test: a few bytes in every mode (VPLAN SPI-01, SPI-02)
class smoke_test extends efspi_vseq_test #(efspi_smoke_vseq);
  `uvm_component_utils(smoke_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass

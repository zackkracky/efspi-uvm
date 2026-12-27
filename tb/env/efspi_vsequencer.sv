// efspi_vsequencer: the handles a virtual sequence needs
class efspi_vsequencer extends uvm_sequencer;
  `uvm_component_utils(efspi_vsequencer)

  efspi_env_cfg                       cfg;
  efspi                               ral;
  uvm_sequencer #(spi_slave_item)     spi_sqr;
  uvm_sequencer #(apb_item)           apb_sqr;            // for addresses the register model does not know
  uvm_tlm_analysis_fifo #(spi_frame)  frames;             // every byte seen on the SPI pins

  function new(string name, uvm_component parent);
    super.new(name, parent);
    frames = new("frames", this);
  endfunction
endclass

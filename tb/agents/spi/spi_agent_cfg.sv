// spi_agent_cfg: interface handle, active or passive, and the SPI mode of the frames to come
class spi_agent_cfg extends uvm_object;
  `uvm_object_utils(spi_agent_cfg)

  virtual spi_if          vif;
  /* verilator lint_off UNUSEDSIGNAL */                   // read through a handle, TOOL_GAPS row 11
  uvm_active_passive_enum is_active = UVM_ACTIVE;
  /* verilator lint_on UNUSEDSIGNAL */
  bit                     cpol      = 1'b0;               // change the mode only while csb is high
  bit                     cpha      = 1'b0;

  function new(string name = "spi_agent_cfg");
    super.new(name);
  endfunction

  // SCK level right after a sampling edge: rising in modes 0 and 3, falling in modes 1 and 2
  function bit sample_level();
    return cpol == cpha;
  endfunction
endclass

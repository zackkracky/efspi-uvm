// hello_test: reset the DUT and check the pins at rest; no agents, no register model
class hello_test extends uvm_test;
  `uvm_component_utils(hello_test)

  virtual apb_if apb_vif;
  virtual spi_if spi_vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", apb_vif))
      `uvm_fatal("NOVIF", "apb_vif not set")
    if (!uvm_config_db#(virtual spi_if)::get(this, "", "spi_vif", spi_vif))
      `uvm_fatal("NOVIF", "spi_vif not set")
  endfunction

  virtual task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    apb_vif.drv_cb.psel    <= 1'b0;                       // no driver in this test: hold the bus idle
    apb_vif.drv_cb.penable <= 1'b0;
    @(negedge apb_vif.presetn);
    @(posedge apb_vif.presetn);
    repeat (20) @(apb_vif.mon_cb);
    if (spi_vif.mon_cb.csb !== 1'b1) `uvm_error("HELLO", "csb is low after reset")
    if (apb_vif.mon_cb.irq !== 1'b0) `uvm_error("HELLO", "irq is high after reset")
    `uvm_info("HELLO", $sformatf("reset released, 20 clocks seen, cycle %0d", apb_vif.cycle), UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

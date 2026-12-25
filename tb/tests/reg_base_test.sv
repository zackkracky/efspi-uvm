// reg_base_test: what the two register tests share
//
// The library sequences do not check a volatile field (uvm_reg_field::configure sets UVM_NO_CHECK), and
// they do not say so. Those registers are read and compared here instead.
class reg_base_test extends efspi_base_test;
  `uvm_component_utils(reg_base_test)

  uvm_reg           volatile_regs[$];
  known_bug_catcher catcher;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    catcher     = known_bug_catcher::type_id::create("catcher");
    catcher.ids = '{"SPI_IDLE"};                          // bashing CTRL.SS after reset shows BUG-06
  endfunction

  virtual function void configure_env();
    cfg.has_scoreboard = 1'b0;                            // bit bashing is not legal traffic
  endfunction

  virtual function void start_of_simulation_phase(uvm_phase phase);
    uvm_report_cb::add(null, catcher);
    volatile_regs = '{env.ral.STATUS, env.ral.RIS, env.ral.MIS, env.ral.RX_FIFO_LEVEL, env.ral.TX_FIFO_LEVEL};
  endfunction

  // Read value while both FIFOs are empty and nothing is unmasked, SI-02
  virtual function uvm_reg_data_t idle_value(uvm_reg rg);
    return (rg == env.ral.STATUS || rg == env.ral.RIS) ? 'h05 : 'h00;
  endfunction

  virtual task check_volatile(string when_read);
    uvm_status_e   status;
    uvm_reg_data_t data;
    foreach (volatile_regs[i]) begin
      volatile_regs[i].read(status, data);
      if (status != UVM_IS_OK || data != idle_value(volatile_regs[i]))
        `uvm_error("REGVAL", $sformatf("%s is 0x%0h %s, expected 0x%0h", volatile_regs[i].get_name(), data,
                                       when_read, idle_value(volatile_regs[i])))
    end
  endtask
endclass

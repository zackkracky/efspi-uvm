// apb_agent_pkg: APB agent and register adapter
package apb_agent_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  typedef struct packed {                                 // one clock of what is not part of a transfer
    bit          in_reset;
    bit          irq;
    int unsigned cycle;
  } apb_pins_t;

  `include "apb_item.sv"
  `include "apb_agent_cfg.sv"
  `include "apb_driver.sv"
  `include "apb_monitor.sv"
  `include "apb_agent.sv"
  `include "apb_reg_adapter.sv"
endpackage

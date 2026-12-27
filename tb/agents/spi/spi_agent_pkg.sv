// spi_agent_pkg: SPI slave agent, a reactive driver and a passive monitor
package spi_agent_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "spi_frame.sv"
  `include "spi_slave_item.sv"
  typedef struct packed {                                 // csb in one clock outside reset
    bit          csb;
    int unsigned cycle;
  } spi_pins_t;

  `include "spi_agent_cfg.sv"
  `include "spi_slave_driver.sv"
  `include "spi_monitor.sv"
  `include "spi_agent.sv"
  `include "spi_slave_seq.sv"
endpackage

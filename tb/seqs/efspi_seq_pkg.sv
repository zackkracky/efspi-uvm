// efspi_seq_pkg: virtual sequences
package efspi_seq_pkg;
  import uvm_pkg::*;
  import spi_agent_pkg::*;
  import efspi_ral_pkg::*;
  import apb_agent_pkg::*;
  import efspi_env_pkg::*;
  `include "uvm_macros.svh"

  `include "efspi_traffic_cfg.sv"
  `include "efspi_base_vseq.sv"
  `include "efspi_smoke_vseq.sv"
  `include "efspi_random_vseq.sv"
  `include "efspi_fifo_vseq.sv"
  `include "efspi_irq_vseq.sv"
  `include "efspi_ctrl_vseq.sv"
  `include "efspi_addr_vseq.sv"
  `include "efspi_reset_vseq.sv"
  `include "efspi_bug05_vseq.sv"
  `include "efspi_bug06_vseq.sv"
  `include "efspi_bug08_vseq.sv"
endpackage

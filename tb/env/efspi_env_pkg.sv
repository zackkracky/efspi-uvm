// efspi_env_pkg: environment, reference model, scoreboard and coverage
package efspi_env_pkg;
  import uvm_pkg::*;
  import apb_agent_pkg::*;
  import spi_agent_pkg::*;
  import efspi_ral_pkg::*;
  `include "uvm_macros.svh"

  `include "efspi_env_cfg.sv"
  `include "efspi_state.sv"
  `include "efspi_ref_model.sv"
  `include "efspi_scoreboard.sv"
  `include "efspi_coverage.sv"
  `include "efspi_vsequencer.sv"
  `include "efspi_env.sv"
endpackage

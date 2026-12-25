// efspi_env_cfg: agent configurations and environment switches, built once by the test
class efspi_env_cfg extends uvm_object;
  apb_agent_cfg apb;
  spi_agent_cfg spi;
  bit           has_scoreboard = 1'b1;                    // register tests write values no driver would

  `uvm_object_utils(efspi_env_cfg)

  function new(string name = "efspi_env_cfg");
    super.new(name);
    apb = apb_agent_cfg::type_id::create("apb");
    spi = spi_agent_cfg::type_id::create("spi");
  endfunction
endclass

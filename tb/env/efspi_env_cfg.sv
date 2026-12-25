// efspi_env_cfg: agent configuration, built once by the test
class efspi_env_cfg extends uvm_object;
  apb_agent_cfg apb;

  `uvm_object_utils(efspi_env_cfg)

  function new(string name = "efspi_env_cfg");
    super.new(name);
    apb = apb_agent_cfg::type_id::create("apb");
  endfunction
endclass

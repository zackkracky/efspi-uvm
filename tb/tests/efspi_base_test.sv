// efspi_base_test: builds the environment and holds the objection; tests override body()
class efspi_base_test extends uvm_test;
  `uvm_component_utils(efspi_base_test)

  localparam time TIMEOUT = 20ms;                         // simulated time; no test needs a tenth of it
  localparam time DRAIN   = 200ns;

  efspi_env_cfg cfg;
  efspi_env     env;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    uvm_root::get().set_timeout(TIMEOUT);
    cfg = efspi_env_cfg::type_id::create("cfg");
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", cfg.apb.vif))
      `uvm_fatal("NOVIF", "apb_vif missing from the config_db")
    uvm_config_db#(efspi_env_cfg)::set(this, "env", "cfg", cfg);
    env = efspi_env::type_id::create("env", this);
  endfunction

  virtual task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    phase.phase_done.set_drain_time(this, DRAIN);
    body();
    phase.drop_objection(this);
  endtask

  virtual task body();
    `uvm_fatal("NOBODY", "efspi_base_test is not a test on its own")
  endtask
endclass

// efspi_env: APB agent and the register model with an explicit predictor
class efspi_env extends uvm_env;
  `uvm_component_utils(efspi_env)

  efspi_env_cfg                 cfg;
  apb_agent                     m_apb;
  efspi                         ral;                      // generated: tb/ral/efspi_ral_pkg.sv
  apb_reg_adapter               adapter;
  uvm_reg_predictor #(apb_item) predictor;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(efspi_env_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("NOCFG", "efspi_env needs cfg in the config_db")
    uvm_config_db#(apb_agent_cfg)::set(this, "m_apb", "cfg", cfg.apb);
    m_apb     = apb_agent::type_id::create("m_apb", this);
    adapter   = apb_reg_adapter::type_id::create("adapter");
    predictor = uvm_reg_predictor#(apb_item)::type_id::create("predictor", this);
    ral = efspi::type_id::create("ral");
    ral.build();
    ral.lock_model();
    ral.reset();
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    ral.default_map.set_sequencer(m_apb.sqr, adapter);
    ral.default_map.set_auto_predict(0);                  // the mirror follows the bus, not the sequence
    predictor.map     = ral.default_map;
    predictor.adapter = adapter;
    m_apb.ap.connect(predictor.bus_in);
  endfunction
endclass

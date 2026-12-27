// efspi_env: both agents, the register model with an explicit predictor, scoreboard and coverage
class efspi_env extends uvm_env;
  `uvm_component_utils(efspi_env)

  efspi_env_cfg                 cfg;
  apb_agent                     m_apb;
  spi_agent                     m_spi;
  efspi                         ral;                      // generated: tb/ral/efspi_ral_pkg.sv
  apb_reg_adapter               adapter;
  uvm_reg_predictor #(apb_item) predictor;
  efspi_scoreboard              sb;
  efspi_coverage                cov;
  efspi_vsequencer              vsqr;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(efspi_env_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("NOCFG", "efspi_env needs cfg in the config_db")
    uvm_config_db#(apb_agent_cfg)::set(this, "m_apb", "cfg", cfg.apb);
    uvm_config_db#(spi_agent_cfg)::set(this, "m_spi", "cfg", cfg.spi);
    m_apb     = apb_agent::type_id::create("m_apb", this);
    m_spi     = spi_agent::type_id::create("m_spi", this);
    vsqr      = efspi_vsequencer::type_id::create("vsqr", this);
    adapter   = apb_reg_adapter::type_id::create("adapter");
    predictor = uvm_reg_predictor#(apb_item)::type_id::create("predictor", this);
    if (cfg.has_scoreboard) begin
      sb  = efspi_scoreboard::type_id::create("sb", this);
      cov = efspi_coverage::type_id::create("cov", this);
    end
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
    vsqr.cfg     = cfg;
    vsqr.ral     = ral;
    vsqr.spi_sqr = m_spi.sqr;
    vsqr.apb_sqr = m_apb.sqr;
    m_spi.frame_ap.connect(vsqr.frames.analysis_export);
    if (cfg.has_scoreboard) begin
      m_apb.ap.connect(sb.apb_imp);
      m_apb.mon.pins_ap.connect(sb.apb_pins_imp);
      m_spi.mon.pins_ap.connect(sb.spi_pins_imp);
      m_spi.start_ap.connect(sb.start_imp);
      m_spi.frame_ap.connect(sb.frame_imp);
      sb.state_ap.connect(cov.state_imp);
      m_spi.frame_ap.connect(cov.frame_imp);
    end
  endfunction
endclass

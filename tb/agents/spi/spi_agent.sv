// spi_agent: monitor always, sequencer and slave driver only when active
class spi_agent extends uvm_agent;
  `uvm_component_utils(spi_agent)

  spi_agent_cfg                   cfg;
  uvm_sequencer #(spi_slave_item) sqr;
  spi_slave_driver                drv;
  spi_monitor                     mon;
  uvm_analysis_port #(spi_frame)  start_ap;               // monitor ports, re-exported
  uvm_analysis_port #(spi_frame)  frame_ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(spi_agent_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("NOCFG", "spi_agent_cfg not set")
    if (cfg.vif == null) `uvm_fatal("NOVIF", "spi_agent_cfg.vif not set")
    is_active = cfg.is_active;
    start_ap  = new("start_ap", this);
    frame_ap  = new("frame_ap", this);
    mon       = spi_monitor::type_id::create("mon", this);
    mon.cfg   = cfg;
    if (get_is_active() == UVM_ACTIVE) begin
      sqr     = uvm_sequencer#(spi_slave_item)::type_id::create("sqr", this);
      drv     = spi_slave_driver::type_id::create("drv", this);
      drv.cfg = cfg;
    end
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    mon.start_ap.connect(start_ap);
    mon.frame_ap.connect(frame_ap);
    if (get_is_active() == UVM_ACTIVE) drv.seq_item_port.connect(sqr.seq_item_export);
  endfunction
endclass

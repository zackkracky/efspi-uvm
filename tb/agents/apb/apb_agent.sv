// apb_agent: monitor always, driver and sequencer when active
class apb_agent extends uvm_agent;
  `uvm_component_utils(apb_agent)

  apb_agent_cfg                 cfg;
  apb_monitor                   mon;
  apb_driver                    drv;
  uvm_sequencer #(apb_item)     sqr;
  uvm_analysis_port #(apb_item) ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(apb_agent_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("NOCFG", "apb_agent needs cfg in the config_db")
    is_active = cfg.is_active;
    mon       = apb_monitor::type_id::create("mon", this);
    if (is_active == UVM_ACTIVE) begin
      drv = apb_driver::type_id::create("drv", this);
      sqr = uvm_sequencer#(apb_item)::type_id::create("sqr", this);
    end
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    mon.vif = cfg.vif;
    ap      = mon.ap;
    if (is_active == UVM_ACTIVE) begin
      drv.vif = cfg.vif;
      drv.seq_item_port.connect(sqr.seq_item_export);
    end
  endfunction
endclass

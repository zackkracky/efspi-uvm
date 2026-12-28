// apb_monitor: publishes every completed transfer with the interrupt line and a time stamp,
// and reset and the interrupt line in every clock
class apb_monitor extends uvm_monitor;
  `uvm_component_utils(apb_monitor)

  virtual apb_if                  vif;
  uvm_analysis_port #(apb_item)   ap;
  uvm_analysis_port #(apb_pins_t) pins_ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap      = new("ap", this);
    pins_ap = new("pins_ap", this);
  endfunction

  virtual task run_phase(uvm_phase phase);
    apb_item item;
    forever begin
      @(vif.mon_cb);                                      // pins first: they show the state before the transfer
      pins_ap.write('{in_reset: !vif.presetn, irq: vif.mon_cb.irq, cycle: vif.mon_cb.cycle});
      if (vif.presetn && vif.mon_cb.psel && vif.mon_cb.penable && vif.mon_cb.pready) begin
        item       = apb_item::type_id::create("item");
        item.write = vif.mon_cb.pwrite;
        item.addr  = vif.mon_cb.paddr;
        item.data  = item.write ? vif.mon_cb.pwdata : vif.mon_cb.prdata;
        item.irq   = vif.mon_cb.irq;
        item.cycle = vif.mon_cb.cycle;
        `uvm_info("APB", item.convert2string(), UVM_HIGH)
        ap.write(item);
      end
    end
  endtask
endclass

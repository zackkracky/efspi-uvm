// apb_monitor: publishes every completed transfer with the interrupt line and a time stamp
class apb_monitor extends uvm_monitor;
  `uvm_component_utils(apb_monitor)

  virtual apb_if                vif;
  uvm_analysis_port #(apb_item) ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  virtual task run_phase(uvm_phase phase);
    apb_item item;
    forever begin
      @(vif.mon_cb);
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

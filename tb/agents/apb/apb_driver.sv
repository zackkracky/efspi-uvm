// apb_driver: APB requester; back to back transfers when idle is 0
class apb_driver extends uvm_driver #(apb_item);
  `uvm_component_utils(apb_driver)

  virtual apb_if vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    vif.drv_cb.psel    <= 1'b0;
    vif.drv_cb.penable <= 1'b0;
    @(negedge vif.presetn);
    @(posedge vif.presetn);
    @(vif.drv_cb);
    forever begin
      seq_item_port.get_next_item(req);
      drive(req);
      seq_item_port.item_done();
    end
  endtask

  virtual task drive(apb_item item);
    repeat (item.idle) @(vif.drv_cb);
    vif.drv_cb.psel   <= 1'b1;
    vif.drv_cb.pwrite <= item.write;
    vif.drv_cb.paddr  <= item.addr;
    vif.drv_cb.pwdata <= item.data;
    @(vif.drv_cb);
    vif.drv_cb.penable <= 1'b1;
    do @(vif.drv_cb); while (!vif.drv_cb.pready);
    if (!item.write) item.data = vif.drv_cb.prdata;
    vif.drv_cb.psel    <= 1'b0;                           // a transfer that follows at once overrides this
    vif.drv_cb.penable <= 1'b0;
  endtask
endclass

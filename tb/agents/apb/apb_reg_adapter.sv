// apb_reg_adapter: register model operation to APB transfer and back
class apb_reg_adapter extends uvm_reg_adapter;
  `uvm_object_utils(apb_reg_adapter)

  int unsigned max_idle = 3;                              // random gap before each transfer, 0 = back to back

  function new(string name = "apb_reg_adapter");
    super.new(name);
    supports_byte_enable = 1'b0;                          // the wrapper has no PSTRB
    provides_responses   = 1'b0;                          // the driver returns read data in the request
  endfunction

  virtual function uvm_sequence_item reg2bus(const ref uvm_reg_bus_op rw);
    apb_item item = apb_item::type_id::create("item");
    item.write = (rw.kind == UVM_WRITE);
    item.addr  = rw.addr[31:0];
    item.data  = rw.data[31:0];
    item.idle  = $urandom_range(max_idle);
    return item;
  endfunction

  virtual function void bus2reg(uvm_sequence_item bus_item, ref uvm_reg_bus_op rw);
    apb_item item;
    if (!$cast(item, bus_item)) `uvm_fatal("ADAPTER", "bus item is not an apb_item")
    rw.kind   = item.write ? UVM_WRITE : UVM_READ;
    rw.addr   = 64'(item.addr);
    rw.data   = 64'(item.data);
    rw.status = UVM_IS_OK;                                // the wrapper has no PSLVERR
  endfunction
endclass

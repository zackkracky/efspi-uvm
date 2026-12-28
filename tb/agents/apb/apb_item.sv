// apb_item: one APB transfer; idle is for the driver, irq and cycle are filled in by the monitor
class apb_item extends uvm_sequence_item;
  rand bit          write;
  rand bit [31:0]   addr;
  rand bit [31:0]   data;                                 // write data, or the data read back
  rand int unsigned idle;                                 // free bus cycles before the transfer
  bit               irq;                                  // interrupt line at the end of the transfer
  int unsigned      cycle;                                // apb_if.cycle at the end of the transfer

  constraint c_idle {idle inside {[0 : 8]};}

  `uvm_object_utils(apb_item)

  function new(string name = "apb_item");
    super.new(name);
  endfunction

  virtual function string convert2string();
    return $sformatf("%s 0x%04h = 0x%08h at cycle %0d", write ? "write" : "read", addr, data, cycle);
  endfunction
endclass

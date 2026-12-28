// efspi_addr_vseq: write every address that differs from a register address in one bit
//
// None of these addresses is in the register map, so nothing may change (SI-12).
class efspi_addr_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_addr_vseq)

  function new(string name = "efspi_addr_vseq");
    super.new(name);
  endfunction

  virtual task body();
    uvm_reg regs[$];
    configure(2'($urandom_range(3)), 8'd8, 1'b1, .start(1'b0));
    wr(ral.IM, 'h15);
    wr(ral.TX_FIFO_THRESHOLD, 5);
    wr(ral.RX_FIFO_THRESHOLD, 10);
    repeat (3) wr(ral.TXDATA, 64'(pattern()));            // queued, so that a stray flush shows
    ral.get_registers(regs);
    foreach (regs[i]) begin
      for (int b = 2; b < 16; b++) write_neighbour(regs[i], b);
      look_all();
    end
    wr(ral.CTRL, SS | EN | RX);
    rx_due = 3;
    drain();
  endtask

  virtual task write_neighbour(uvm_reg rg, int b);
    apb_item item = apb_item::type_id::create("item");
    item.addr  = 32'(rg.get_address()) ^ (32'd1 << b);
    if (ral.default_map.get_reg_by_offset(64'(item.addr)) != null) return;
    item.write = 1'b1;
    item.data  = ~32'(rg.get_mirrored_value());           // a write that gets through changes every bit
    start_item(item, -1, p_sequencer.apb_sqr);
    finish_item(item);
  endtask

  virtual task look_all();
    uvm_reg regs[$] = '{ral.CFG, ral.CTRL, ral.PR, ral.GCLK, ral.IM, ral.TX_FIFO_THRESHOLD,
                        ral.RX_FIFO_THRESHOLD, ral.STATUS, ral.TX_FIFO_LEVEL, ral.RX_FIFO_LEVEL, ral.RIS};
    foreach (regs[i]) look(regs[i]);
  endtask
endclass

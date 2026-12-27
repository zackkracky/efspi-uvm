// efspi_reset_vseq: reset at a random moment of the traffic, look at every register, then work normally
class efspi_reset_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_reset_vseq)

  function new(string name = "efspi_reset_vseq");
    super.new(name);
  endfunction

  virtual task body();
    for (int unsigned round = 0; round < 12; round++) begin
      configure(2'(round), 8'($urandom_range(16, 4)), 1'b1);
      wr(ral.IM, 64'($urandom_range(63, 1)));
      wr(ral.TX_FIFO_THRESHOLD, 64'($urandom_range(15, 1)));
      wr(ral.RX_FIFO_THRESHOLD, 64'($urandom_range(15, 1)));
      repeat ($urandom_range(12, 1)) wr(ral.TXDATA, 64'(pattern()));
      clocks($urandom_range(40 * 32'(pr)));               // up to about five bytes
      reset();
      look_all();
      configure(2'($urandom_range(3)), 8'd4, 1'b1);
      repeat (2) send(pattern());
      rx_due = 2;
      drain();
    end
  endtask

  virtual task reset();
    p_sequencer.cfg.apb.vif.reset();
    ral.reset();
    rx_due = 0;
    clocks(4);
  endtask

  virtual task look_all();
    uvm_reg regs[$] = '{ral.STATUS, ral.RIS, ral.MIS, ral.TX_FIFO_LEVEL, ral.RX_FIFO_LEVEL, ral.CFG, ral.CTRL,
                        ral.PR, ral.GCLK, ral.IM, ral.TX_FIFO_THRESHOLD, ral.RX_FIFO_THRESHOLD};
    foreach (regs[i]) look(regs[i]);
  endtask
endclass

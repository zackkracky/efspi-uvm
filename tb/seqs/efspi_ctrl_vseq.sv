// efspi_ctrl_vseq: CTRL, GCLK and PR: stop and resume, disabled receive, unselected bytes, every speed class
class efspi_ctrl_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_ctrl_vseq)

  function new(string name = "efspi_ctrl_vseq");
    super.new(name);
  endfunction

  virtual task body();
    bit [7:0] speeds[8] = '{8'd2, 8'd3, 8'd4, 8'd5, 8'd8, 8'd63, 8'd128, 8'd255};
    for (int unsigned mode = 0; mode < 4; mode++) begin
      configure(2'(mode), 8'd16, 1'b1);
      done_pulse();
      pause(ral.CTRL, SS | RX, SS | EN | RX);
      pause(ral.GCLK, 0, 1);
      lost_when_gated();
      no_receive();
      unselected();
      queued_unselected();
      read_back();
    end
    foreach (speeds[i]) begin                             // no receive: PR 2 and 3 are BUG-05
      configure(2'($urandom_range(3)), speeds[i], 1'b0);
      repeat (2) send(pattern());
      drain();
    end
  endtask

  virtual task done_pulse();                              // STATUS.done shows between a byte and idle
    send(pattern());
    rx_due = 1;
    poll(DONE, DONE);
    drain();
  endtask

  virtual task pause(uvm_reg rg, uvm_reg_data_t stop, uvm_reg_data_t go);
    repeat (2) send(pattern());
    rx_due = 2;
    clocks(5 * 32'(pr));                                  // inside the first byte
    wr(rg, stop);
    repeat (3) begin
      clocks(100);
      look(ral.STATUS);
      look(ral.TX_FIFO_LEVEL);
    end
    wr(rg, go);
    drain();
  endtask

  virtual task lost_when_gated();                         // SI-08
    wr(ral.GCLK, 0);
    wr(ral.TXDATA, 64'(pattern()));
    wr(ral.GCLK, 1);
    clocks(300);
    look(ral.STATUS);
    look(ral.TX_FIFO_LEVEL);
  endtask

  virtual task no_receive();
    wr(ral.CTRL, SS | EN);
    repeat (3) send(pattern());
    drain();
    look(ral.RX_FIFO_LEVEL);
  endtask

  virtual task queued_unselected();                       // SCK stopped: the bytes wait for SS
    wr(ral.CTRL, 0);
    repeat (3) wr(ral.TXDATA, 64'(pattern()));
    look(ral.TX_FIFO_LEVEL);
    wr(ral.CTRL, SS | EN | RX);
    rx_due = 3;
    drain();
  endtask

  virtual task read_back();                               // every read/write register, with values in use
    uvm_reg regs[$] = '{ral.CFG, ral.CTRL, ral.PR, ral.GCLK, ral.IM,
                        ral.TX_FIFO_THRESHOLD, ral.RX_FIFO_THRESHOLD};
    wr(ral.IM, 64'($urandom_range(63)));
    wr(ral.TX_FIFO_THRESHOLD, 64'($urandom_range(15)));
    wr(ral.RX_FIFO_THRESHOLD, 64'($urandom_range(15)));
    foreach (regs[i]) look(regs[i]);
  endtask

  virtual task unselected();                              // SI-07: sent, but no slave sees it
    wr(ral.CTRL, EN);
    repeat (2) wr(ral.TXDATA, 64'(pattern()));
    wait_idle();
    look(ral.TX_FIFO_LEVEL);
    clocks(2 * 32'(pr));
    wr(ral.CTRL, SS | EN | RX);
  endtask
endclass

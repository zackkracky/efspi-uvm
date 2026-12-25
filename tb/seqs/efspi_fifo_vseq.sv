// efspi_fifo_vseq: fill, overflow, drain and flush both FIFOs, looking at level and flags at every step
class efspi_fifo_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_fifo_vseq)

  localparam int unsigned DEPTH = efspi_ref_model::DEPTH;

  function new(string name = "efspi_fifo_vseq");
    super.new(name);
  endfunction

  virtual task body();
    bit [3:0] thresholds[4] = '{4'd0, 4'd1, 4'd8, 4'd15};
    foreach (thresholds[i]) begin
      configure(2'(i), 8'd4, 1'b1, .start(1'b0));         // SCK stopped: the TX FIFO fills up
      wr(ral.TX_FIFO_THRESHOLD, 64'(thresholds[i]));
      wr(ral.RX_FIFO_THRESHOLD, 64'(thresholds[i]));
      fill_and_drain();
      flush_tx();
      flush_rx();
    end
  endtask

  virtual task look_all();
    look(ral.STATUS);
    look(ral.TX_FIFO_LEVEL);
    look(ral.RX_FIFO_LEVEL);
    look(ral.RIS);
    wr(ral.IC, 'h3F);
    look(ral.RIS);
  endtask

  virtual task fill_and_drain();
    look_all();
    repeat (DEPTH + 3) begin                              // one in the shift register, 16 queued, 2 dropped
      wr(ral.TXDATA, 64'(pattern()));
      look_all();
    end
    wr(ral.CTRL, SS | EN | RX);
    repeat (DEPTH + 1) begin                              // 17 bytes arrive, the last one is dropped
      clocks(8 * 32'(pr));
      look_all();
    end
    wait_idle();
    look_all();
    rx_due = DEPTH;
    while (rx_due != 0) begin
      recv();
      look_all();
    end
  endtask

  virtual task flush_tx();                                // the byte in the shift register still goes out
    wr(ral.CTRL, SS | RX);
    repeat (5) wr(ral.TXDATA, 64'(pattern()));
    look_all();
    wr(ral.TX_FIFO_FLUSH, 1);
    look_all();
    wr(ral.CTRL, SS | EN | RX);
    rx_due = 1;
    drain();
  endtask

  virtual task flush_rx();
    repeat (6) send(pattern());
    wait_idle();
    look_all();
    wr(ral.RX_FIFO_FLUSH, 1);
    look_all();
    send(pattern());                                      // the FIFO works after a flush
    rx_due = 1;
    drain();
  endtask
endclass

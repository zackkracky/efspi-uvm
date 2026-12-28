// efspi_random_vseq: rounds of random traffic, each with a new random set-up
class efspi_random_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_random_vseq)

  int unsigned n_rounds = 6;

  function new(string name = "efspi_random_vseq");
    super.new(name);
  endfunction

  virtual task body();
    efspi_traffic_cfg c = efspi_traffic_cfg::type_id::create("c");
    repeat (n_rounds) begin
      if (c.randomize() == 0) `uvm_fatal("RAND", "efspi_traffic_cfg did not randomize")
      `uvm_info("ROUND", c.convert2string(), UVM_LOW)
      configure(c.mode, c.pr, c.rx_en);
      wr(ral.TX_FIFO_THRESHOLD, 64'(c.tx_thr));
      wr(ral.RX_FIFO_THRESHOLD, 64'(c.rx_thr));
      wr(ral.IM, 64'(c.im));
      repeat (c.n_ops) operation(c.rx_en);
      drain();
    end
  endtask

  virtual task operation(bit rx_en);
    randcase
      8: repeat ($urandom_range(6, 1)) send_random(rx_en);
      5: repeat ($urandom_range(6, 1)) if (rx_due != 0) recv();
      2: look(ral.STATUS);
      1: look(ral.TX_FIFO_LEVEL);
      1: look(ral.RX_FIFO_LEVEL);
      2: look(ral.RIS);
      1: look(ral.MIS);
      2: wr(ral.IC, 64'($urandom_range(63)));
      1: wr(ral.IM, 64'($urandom_range(63)));
      1: wr(ral.TX_FIFO_THRESHOLD, 64'($urandom_range(15)));
      1: wr(ral.RX_FIFO_THRESHOLD, 64'($urandom_range(15)));
      2: clocks($urandom_range(200));
    endcase
  endtask

  // With rx_en, send only what the RX FIFO can hold: whether a read beats an overflow is not predictable
  virtual task send_random(bit rx_en);
    if (rx_en) begin
      if (rx_due == efspi_ref_model::DEPTH) return;
      rx_due++;
    end
    send(pattern());
  endtask
endclass

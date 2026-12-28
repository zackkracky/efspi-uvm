// efspi_irq_vseq: every flag set and clear, masked and unmasked, in every FIFO state that raises it
class efspi_irq_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_irq_vseq)

  function new(string name = "efspi_irq_vseq");
    super.new(name);
  endfunction

  virtual task body();
    configure(2'($urandom_range(3)), 8'd4, 1'b1, .start(1'b0));
    wr(ral.TX_FIFO_THRESHOLD, 4);
    wr(ral.RX_FIFO_THRESHOLD, 3);
    walk_flags();                                         // TXE, RXE, TXB
    repeat (8) wr(ral.TXDATA, 64'(pattern()));
    walk_flags();                                         // RXE only
    repeat (9) wr(ral.TXDATA, 64'(pattern()));
    walk_flags();                                         // TXF
    wr(ral.TX_FIFO_FLUSH, 1);
    repeat (15) wr(ral.TXDATA, 64'(pattern()));
    wr(ral.CTRL, SS | EN | RX);
    wait_idle();
    walk_flags();                                         // RXF
    rx_due = 16;
    repeat (8) recv();
    walk_flags();                                         // RXA
    drain();
    walk_flags();
  endtask

  virtual task walk_flags();
    wr(ral.IC, 'h3F);                                     // drop what earlier states left behind
    look(ral.RIS);
    for (int f = 0; f < 6; f++) begin
      wr(ral.IM, 64'd1 << f);                             // irq is checked on every transfer
      look(ral.MIS);
      wr(ral.IC, 64'd1 << f);
      look(ral.RIS);
      look(ral.MIS);
    end
    wr(ral.IM, 0);
    look(ral.MIS);
  endtask
endclass

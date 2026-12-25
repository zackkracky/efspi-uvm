// efspi_bug08_vseq: read RXDATA once at every offset around the arrival of a byte
//
// The prescaler runs freely, so the arrival moves by a clock and one or two offsets can meet it.
class efspi_bug08_vseq extends efspi_base_vseq;
  `uvm_object_utils(efspi_bug08_vseq)

  localparam int unsigned FIRST = 30, LAST = 60;          // clocks after TXDATA; the byte arrives in between

  int unsigned n_offsets, n_lost;

  function new(string name = "efspi_bug08_vseq");
    super.new(name);
  endfunction

  virtual task body();
    apb_reg_adapter adapter;
    if (!$cast(adapter, ral.default_map.get_adapter())) `uvm_fatal("ADAPTER", "not an apb_reg_adapter")
    adapter.max_idle = 0;                                 // the offset has to be exact
    configure(2'b00, 8'd4, 1'b1);
    for (int unsigned offset = FIRST; offset <= LAST; offset++) begin
      uvm_reg_data_t data, level;
      spi_frame      frame;
      wr(ral.TXDATA, 64'(pattern()));
      clocks(offset);
      rd(ral.RXDATA, data);
      wait_idle();
      clocks(4);
      rd(ral.RX_FIFO_LEVEL, level);
      if (!p_sequencer.frames.try_get(frame)) `uvm_fatal("NOFRAME", "no byte on the SPI pins")
      n_offsets++;
      if (level == 0 && data != 64'(frame.miso)) begin    // neither read nor still in the FIFO
        n_lost++;
        `uvm_info("LOST", $sformatf("byte 0x%02h lost, RXDATA read 0x%02h at offset %0d",
                                    frame.miso, data, offset), UVM_LOW)
      end
      wr(ral.RX_FIFO_FLUSH, 1);
    end
  endtask
endclass

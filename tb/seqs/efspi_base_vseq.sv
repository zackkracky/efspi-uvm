// efspi_base_vseq: driver-level steps every virtual sequence is built from
class efspi_base_vseq extends uvm_sequence;
  `uvm_object_utils(efspi_base_vseq)
  `uvm_declare_p_sequencer(efspi_vsequencer)

  localparam uvm_reg_data_t SS = 1, EN = 2, RX = 4;       // CTRL bits
  localparam bit [7:0] TX_E = 8'h01, TX_F = 8'h02, RX_E = 8'h04, BUSY = 8'h40, DONE = 8'h80;  // STATUS bits
  localparam int unsigned MAX_POLLS = 20_000;

  efspi        ral;
  int unsigned rx_due;                                    // bytes sent that RXDATA still has to return
  bit [7:0]    pr;

  function new(string name = "efspi_base_vseq");
    super.new(name);
  endfunction

  virtual task pre_start();
    ral = p_sequencer.ral;
  endtask

  virtual task wr(uvm_reg rg, uvm_reg_data_t data);
    uvm_status_e status;
    rg.write(status, data, .parent(this));
    if (status != UVM_IS_OK) `uvm_error("REGACC", {"write to ", rg.get_name(), " failed"})
  endtask

  virtual task rd(uvm_reg rg, output uvm_reg_data_t data);
    uvm_status_e status;
    rg.read(status, data, .parent(this));
    if (status != UVM_IS_OK) `uvm_error("REGACC", {"read of ", rg.get_name(), " failed"})
  endtask

  virtual task look(uvm_reg rg);                          // read for the scoreboard, value not needed here
    uvm_reg_data_t data;
    rd(rg, data);
  endtask

  virtual task clocks(int unsigned n);
    repeat (n) @(p_sequencer.cfg.apb.vif.mon_cb);
  endtask

  // Select a mode with the slave released, let SCK reach its idle level, then select the slave.
  // Skipping the wait is BUG-06. GCLK first: SI-08.
  virtual task configure(bit [1:0] mode, bit [7:0] prescaler, bit rx_en, bit start = 1'b1);
    pr = prescaler;
    wr(ral.GCLK, 1);
    wr(ral.CTRL, EN);
    wr(ral.CFG, 64'(mode));
    wr(ral.PR, 64'(pr));
    p_sequencer.cfg.spi.cpol = mode[0];
    p_sequencer.cfg.spi.cpha = mode[1];
    clocks(256 + 32'(pr));                                // the prescaler counter may have to wrap once
    wr(ral.CTRL, SS | (start ? EN : 0) | (rx_en ? RX : 0));
  endtask

  // Wait until (STATUS & mask) == value
  virtual task poll(bit [7:0] mask, bit [7:0] value, int unsigned gap = 0);
    uvm_reg_data_t data;
    repeat (MAX_POLLS) begin
      rd(ral.STATUS, data);
      if ((data[7:0] & mask) == value) return;
      clocks(gap);
    end
    `uvm_fatal("STALL", $sformatf("STATUS & 0x%02h never became 0x%02h", mask, value))
  endtask

  virtual task send(bit [7:0] data);
    poll(TX_F, 0, 32'(pr));
    wr(ral.TXDATA, 64'(data));
  endtask

  virtual task recv();
    poll(RX_E, 0, 32'(pr));                               // never read an empty FIFO: SI-06, BUG-08
    look(ral.RXDATA);
    if (rx_due != 0) rx_due--;
  endtask

  virtual task wait_idle();
    poll(TX_E | BUSY, TX_E, 32'(pr));
  endtask

  virtual task drain();                                   // finish all traffic and empty the RX FIFO
    wait_idle();
    while (rx_due != 0) recv();
  endtask

  virtual function bit [7:0] pattern();                   // corner values as often as random ones
    randcase
      1: return 8'h00;
      1: return 8'hFF;
      1: return 8'hAA;
      1: return 8'h55;
      2: return 8'h01 << $urandom_range(7);
      6: return 8'($urandom);
    endcase
  endfunction
endclass

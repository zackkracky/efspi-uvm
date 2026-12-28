// efspi_scoreboard: compares every APB read, every SPI byte, and csb and the interrupt line in every
// clock with the model
`uvm_analysis_imp_decl(_apb)
`uvm_analysis_imp_decl(_start)
`uvm_analysis_imp_decl(_frame)
`uvm_analysis_imp_decl(_apb_pins)
`uvm_analysis_imp_decl(_spi_pins)

class efspi_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(efspi_scoreboard)

  uvm_analysis_imp_apb #(apb_item, efspi_scoreboard)    apb_imp;
  uvm_analysis_imp_start #(spi_frame, efspi_scoreboard) start_imp;
  uvm_analysis_imp_frame #(spi_frame, efspi_scoreboard) frame_imp;
  uvm_analysis_imp_apb_pins #(apb_pins_t, efspi_scoreboard) apb_pins_imp;
  uvm_analysis_imp_spi_pins #(spi_pins_t, efspi_scoreboard) spi_pins_imp;
  uvm_analysis_port #(efspi_state)                      state_ap;

  efspi_ref_model model;
  int unsigned    n_mosi, n_miso, n_reads;                // comparisons made
  int unsigned    n_bug07;                                // reads explained by BUG-07

  local bit          in_reset = 1'b1;                     // the power-up reset interrupts nothing
  local bit          irq_wrong, csb_wrong;                // report a wrong level once, not in every clock
  local bit          last_ss;                             // CTRL.SS before the write in cycle ctrl_at
  local int unsigned ctrl_at, clear_at;                   // cycle of the last CTRL and IC write

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_imp   = new("apb_imp", this);
    start_imp = new("start_imp", this);
    frame_imp = new("frame_imp", this);
    apb_pins_imp = new("apb_pins_imp", this);
    spi_pins_imp = new("spi_pins_imp", this);
    state_ap  = new("state_ap", this);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    model = efspi_ref_model::type_id::create("model");
  endfunction

  // SPI side

  virtual function void write_start(spi_frame frame);
    model.advance(frame.cycle);
    model.frame_start();
  endfunction

  virtual function void write_frame(spi_frame frame);
    bit [7:0] mosi;
    model.advance(frame.cycle);
    if (!model.frame_done(frame.miso, mosi))
      `uvm_error("SB_EXTRA", $sformatf("MOSI byte 0x%02h, but none was due", frame.mosi))
    else if (frame.mosi != mosi)
      `uvm_error("SB_MOSI", $sformatf("MOSI byte 0x%02h, expected 0x%02h", frame.mosi, mosi))
    n_mosi++;
    if (!model.sck_disturbed && frame.sck_period != model.sck_period())
      `uvm_error("SB_SCK", $sformatf("SCK period is %0d clocks (0 = uneven), expected %0d with PR = %0d",
                                     frame.sck_period, model.sck_period(), model.pr))
  endfunction

  // The monitors run in any order, so csb can arrive before or after a CTRL write of the same clock
  virtual function void write_spi_pins(spi_pins_t pins);
    bit ss    = pins.cycle == ctrl_at ? last_ss : model.ctrl[0];
    bit wrong = pins.csb == ss;
    if (wrong && !csb_wrong)
      `uvm_error("SB_CSB", $sformatf("csb is %0d with CTRL.SS = %0d, cycle %0d", pins.csb, ss, pins.cycle))
    csb_wrong = wrong;
  endfunction

  // APB side

  virtual function void write_apb_pins(apb_pins_t pins);
    if (pins.in_reset) begin
      if (!in_reset) publish_reset();
      model.reset(pins.cycle);
      ctrl_at  = 0;
      clear_at = 0;
    end else begin
      model.advance(pins.cycle);
      check_irq(pins.irq, pins.cycle);
    end
    in_reset = pins.in_reset;
  endfunction

  virtual function void write_apb(apb_item item);
    model.advance(item.cycle);
    if (item.write) begin
      if (item.addr[15:0] == 16'h000c) begin
        last_ss = model.ctrl[0];
        ctrl_at = item.cycle;
      end
      if (item.addr[15:0] == 16'hff0c) clear_at = item.cycle;
      model.write(item.addr[15:0], item.data);
    end
    else check_read(item.addr[15:0], item.data);
    publish(item);
  endfunction

  virtual function void check_irq(bit irq, int unsigned cycle);
    bit [5:0] must, may;
    bit       high, low;
    model.ris_range(must, may);
    high = irq && (may & model.im) == 0 && cycle > clear_at + 1;   // a clear takes one clock to show
    low  = !irq && (must & model.im) != 0;
    if (high && !irq_wrong)
      `uvm_error("SB_IRQ", $sformatf("irq is high, but no enabled flag is set (IM = 0x%02h)", model.im))
    if (low && !irq_wrong)
      `uvm_error("SB_IRQ", $sformatf("irq is low with enabled flags 0x%02h set", must & model.im))
    irq_wrong = high || low;
  endfunction

  virtual function void check_read(bit [15:0] addr, bit [31:0] data);
    n_reads++;
    case (addr)
      16'h0000: check_rxdata(data);
      16'h0008: compare("CFG", data, 32'(model.cfg));
      16'h000c: compare("CTRL", data, 32'(model.ctrl));
      16'h0010: compare("PR", data, 32'(model.pr));
      16'h0014: check_status(data);
      16'hfe00: check_level("RX_FIFO_LEVEL", data, 1'b0);
      16'hfe04: compare("RX_FIFO_THRESHOLD", data, 32'(model.rx_thr));
      16'hfe10: check_level("TX_FIFO_LEVEL", data, 1'b1);
      16'hfe14: compare("TX_FIFO_THRESHOLD", data, 32'(model.tx_thr));
      16'hff00: compare("IM", data, 32'(model.im));
      16'hff04: check_flags("MIS", data, model.im);
      16'hff08: check_flags("RIS", data, '1);
      16'hff10: compare("GCLK", data, 32'(model.gclk));
      default:  n_reads--;                                // write-only: read data undefined, SI-06
    endcase
  endfunction

  virtual function void compare(string name, bit [31:0] got, bit [31:0] want);
    if (got != want) `uvm_error("SB_REG", $sformatf("%s reads 0x%0h, expected 0x%0h", name, got, want))
  endfunction

  virtual function void check_rxdata(bit [31:0] data);
    bit [7:0] want;
    if (!model.read_rxdata(want)) begin
      n_reads--;
      return;
    end
    n_miso++;
    if (data == 32'(want)) return;
    if (model.pr < 4 && data[31:8] == 0 && data[6:0] == want[7:1]) // BUG-05 exactly; bit 7 is the MISO level before
      `uvm_error("SB_RXLATE", $sformatf("RXDATA reads 0x%0h, 0x%02h one bit late", data, want))
    else
      `uvm_error("SB_RXDATA", $sformatf("RXDATA reads 0x%0h, expected 0x%02h", data, want))
  endfunction

  virtual function void check_flags(string name, bit [31:0] data, bit [5:0] mask);
    bit [5:0] must, may;
    model.ris_range(must, may);
    if ((data & ~32'(may & mask)) != 0 || (32'(must & mask) & ~data) != 0)
      `uvm_error("SB_FLAGS", $sformatf("%s reads 0x%02h; must have 0x%02h, may have 0x%02h", name, data,
                                       must & mask, may & mask))
    else if (mask == '1) model.saw_ris(data[5:0]);
  endfunction

  virtual function void check_level(string name, bit [31:0] data, bit is_tx);
    int unsigned lo, hi;
    if (is_tx) model.tx_range(lo, hi);
    else       model.rx_range(lo, hi);
    for (int unsigned occ = lo; occ <= hi; occ++)
      if (data == 32'(occ % efspi_ref_model::DEPTH)) begin // SI-05
        if (is_tx) model.saw_tx(occ);
        else       model.saw_rx(occ);
        return;
      end
    `uvm_error("SB_LEVEL", $sformatf("%s reads %0d, expected %0d to %0d", name, data, lo, hi))
  endfunction

  // STATUS: {done, busy, RX_A, TX_B, RX_F, RX_E, TX_F, TX_E}
  virtual function void check_status(bit [31:0] data);
    bit tx_ok, rx_ok, busy_must, busy_may;
    tx_ok = match_fifo({data[4], data[1], data[0]}, 1'b1);
    rx_ok = match_fifo({data[5], data[3], data[2]}, 1'b0);
    model.busy_range(busy_must, busy_may);
    if (!tx_ok || !rx_ok || data[31:8] != 0)
      `uvm_error("SB_STATUS", $sformatf("STATUS reads 0x%0h, FIFO flags do not fit %s", data, occupancy()))
    if ((data[6] && !busy_may) || (!data[6] && busy_must))
      `uvm_error("SB_BUSY", $sformatf("STATUS.busy is %0d with %0d bytes pending", data[6], model.pending()))
    if (data[7] && !model.done_may()) `uvm_error("SB_DONE", "STATUS.done is high with no byte ending")
    if (data[0] && !data[6]) model.saw_idle();
  endfunction

  // Do the three flags of one FIFO fit an occupancy the model allows?
  virtual function bit match_fifo(bit [2:0] flags, bit is_tx);
    int unsigned lo, hi;
    if (is_tx) model.tx_range(lo, hi);
    else       model.rx_range(lo, hi);
    for (int unsigned occ = lo; occ <= hi; occ++) begin
      bit [2:0] spec  = is_tx ? model.tx_flags(occ, 1'b0) : model.rx_flags(occ, 1'b0);
      bit [2:0] bug07 = is_tx ? model.tx_flags(occ, 1'b1) : model.rx_flags(occ, 1'b1);
      if (flags != spec && flags != bug07) continue;
      if (flags != spec) n_bug07++;
      if (is_tx && flags[1:0] != 0) model.saw_tx(occ);    // empty or full pins the occupancy down
      if (!is_tx && flags[1:0] != 0) model.saw_rx(occ);
      if (flags[1:0] == 0) narrow(is_tx, lo, hi);
      return 1'b1;
    end
    return 1'b0;
  endfunction

  // Neither empty nor full rules out 0 and 16; tell the model when one value is left
  virtual function void narrow(bit is_tx, int unsigned lo, int unsigned hi);
    if (lo == 0) lo++;
    if (hi == efspi_ref_model::DEPTH) hi--;
    if (lo != hi) return;
    if (is_tx) model.saw_tx(lo);
    else       model.saw_rx(lo);
  endfunction

  virtual function string occupancy();
    int unsigned tx_lo, tx_hi, rx_lo, rx_hi;
    model.tx_range(tx_lo, tx_hi);
    model.rx_range(rx_lo, rx_hi);
    return $sformatf("TX %0d to %0d, RX %0d to %0d", tx_lo, tx_hi, rx_lo, rx_hi);
  endfunction

  // The state a reset interrupts
  virtual function void publish_reset();
    efspi_state state = snapshot();
    state.in_reset = 1'b1;
    state_ap.write(state);
  endfunction

  virtual function void publish(apb_item item);
    efspi_state state = snapshot();
    state.write  = item.write;
    state.addr   = item.addr[15:0];
    state.data   = item.data;
    state.irq    = item.irq;
    state_ap.write(state);
  endfunction

  virtual function efspi_state snapshot();
    efspi_state state = efspi_state::type_id::create("state");
    state.mode   = model.cfg;
    state.pr     = model.pr;
    state.ctrl   = model.ctrl;
    state.gclk   = model.gclk;
    state.tx_thr = model.tx_thr;
    state.rx_thr = model.rx_thr;
    state.im     = model.im;
    model.tx_range(state.tx_lo, state.tx_hi);
    model.rx_range(state.rx_lo, state.rx_hi);
    state.on_pins = model.byte_on_pins();
    return state;
  endfunction

  virtual function void check_phase(uvm_phase phase);
    if (model.pending() != 0)
      `uvm_error("SB_LEFT", $sformatf("%0d bytes never appeared on MOSI", model.pending()))
    if (n_mosi == 0 && n_reads == 0) `uvm_error("SB_NOTHING", "the test ended without a comparison")
  endfunction

  virtual function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf("compared %0d MOSI bytes, %0d RXDATA bytes, %0d reads; %0d of them show BUG-07",
                              n_mosi, n_miso, n_reads, n_bug07), UVM_LOW)
  endfunction
endclass

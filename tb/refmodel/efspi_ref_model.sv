// efspi_ref_model: what the datasheet and docs/SPEC_ISSUES.md say the controller does, byte by byte
//
// Neither bus shows the exact clock in which a byte leaves the TX FIFO or enters the RX FIFO. The model
// keeps a range of possible occupancies instead: one value most of the time, two while a byte moves.
// Reads that rule one of them out narrow the range. Stimulus with no predictable result is a REF_STIM
// fatal, so a sequence cannot wander into it unnoticed.
class efspi_ref_model extends uvm_object;
  `uvm_object_utils(efspi_ref_model)

  localparam int unsigned DEPTH       = 16;               // 2^FAW, EF_SPI.yaml
  localparam int unsigned NEVER       = '1;
  localparam int unsigned TAKE_CYCLES = 4;                // idle shift register takes a queued byte
  localparam int unsigned FLAG_CYCLES = 3;                // condition true for this long: RIS must show it
  localparam int unsigned WRAP_CYCLES = 256;              // prescaler counter after a stop or a PR write

  localparam int unsigned TXE = 0, TXF = 1, RXE = 2, RXF = 3, TXB = 4, RXA = 5;

  // registers
  bit [1:0] cfg;                                          // {cpha, cpol}
  bit [2:0] ctrl;                                         // {rx_en, enable, SS}
  bit [7:0] pr;
  bit       gclk;
  bit [3:0] tx_thr, rx_thr;
  bit [5:0] im;

  // bytes
  protected bit [7:0]    tx_q[$];                         // accepted, not yet complete on MOSI
  protected bit [7:0]    rx_q[$];                         // complete on MISO, not yet read
  protected bit          in_frame;                        // between the first and last sampling edge
  protected bit          tx_moving;                       // the shift register may be between two bytes
  protected bit          rx_moving;                       // the newest byte may not be in the RX FIFO yet
  protected bit          ending;                          // tx_moving because a byte just ended, needs SCK
  protected bit          blind;                           // bytes may be leaving with csb high, SI-07
  protected int unsigned settle_at;                       // cycle by which both have surely finished
  protected int unsigned now;

  // sticky interrupt flags, SI-04
  protected bit [5:0]    ris_must, ris_may;
  protected int unsigned since[6];                        // condition surely true since this cycle

  bit sck_disturbed;                                      // SCK was stopped or retimed in this frame

  function new(string name = "efspi_ref_model");
    super.new(name);
    reset();
  endfunction

  virtual function void reset(int unsigned cycle = 0);
    cfg    = '0;
    ctrl   = '0;
    pr     = 8'd2;
    gclk   = 1'b0;
    tx_thr = '0;
    rx_thr = '0;
    im     = '0;
    tx_q.delete();
    rx_q.delete();
    in_frame      = 1'b0;
    tx_moving     = 1'b0;
    rx_moving     = 1'b0;
    ending        = 1'b0;
    blind         = 1'b0;
    sck_disturbed = 1'b0;
    settle_at     = NEVER;
    now           = cycle;
    ris_must      = '0;
    ris_may       = '0;
    foreach (since[f]) since[f] = NEVER;
    track();
  endfunction

  // Let time pass; call before looking at or changing anything
  virtual function void advance(int unsigned cycle);
    if ((tx_moving || rx_moving) && cycle >= settle_at) begin
      latch_flags(settle_at);
      now = settle_at;
      settle();
    end
    latch_flags(cycle);
    now = cycle;
  endfunction

  protected function void settle();
    tx_moving = 1'b0;
    rx_moving = 1'b0;
    ending    = 1'b0;
    settle_at = NEVER;
    track();
  endfunction

  // After the last sampling edge: up to three SCK half periods, then the FIFO accesses
  protected function int unsigned byte_end_cycles();
    return 2 * int'(pr) + 8;
  endfunction

  // SCK stopped, restarted or retimed: the shift register finishes later, or not until it runs again
  protected function void sck_changed();
    if (in_frame) sck_disturbed = 1'b1;
    if (ending) settle_at = sck_runs() ? now + WRAP_CYCLES + byte_end_cycles() : NEVER;
  endfunction

  virtual function bit sck_runs();
    return ctrl[1] && gclk;
  endfunction

  virtual function void tx_range(output int unsigned lo, output int unsigned hi);
    int unsigned n = tx_q.size();
    lo = 0;
    hi = 0;
    if (n == 0) return;
    lo = blind ? 0 : n - 1;                               // one byte sits in the shift register
    hi = (blind || tx_moving) ? n : n - 1;
    if (hi > DEPTH) hi = DEPTH;
  endfunction

  virtual function void rx_range(output int unsigned lo, output int unsigned hi);
    hi = rx_q.size();
    lo = rx_moving ? hi - 1 : hi;
  endfunction

  // {below, full, empty} for one occupancy. wrapped = the 4-bit level reads 0 when full, BUG-07
  virtual function bit [2:0] tx_flags(int unsigned occ, bit wrapped);
    int unsigned level = wrapped ? occ % DEPTH : occ;
    return {level < int'(tx_thr), occ == DEPTH, occ == 0};
  endfunction

  virtual function bit [2:0] rx_flags(int unsigned occ, bit wrapped);
    int unsigned level = wrapped ? occ % DEPTH : occ;
    return {level > int'(rx_thr), occ == DEPTH, occ == 0};
  endfunction

  // A read showed the occupancy: does that end the move?
  virtual function void saw_tx(int unsigned occ);
    if (!blind && tx_moving && tx_q.size() > 0 && occ == tx_q.size() - 1) settle();
  endfunction

  virtual function void saw_rx(int unsigned occ);
    if (!rx_moving || occ != rx_q.size()) return;
    rx_moving = 1'b0;
    track();
  endfunction

  // must: busy has to read 1; may: it is allowed to
  virtual function void busy_range(output bit must, output bit may);
    must = in_frame || (!tx_moving && !blind && tx_q.size() > 0);
    may  = must || tx_moving || blind;
  endfunction

  virtual function bit done_may();                        // done is a pulse after a byte
    return tx_moving || blind;
  endfunction

  virtual function void saw_idle();                       // STATUS: TX FIFO empty and not busy
    if (blind) begin
      tx_q.delete();
      blind = 1'b0;
    end
    if (tx_q.size() == 0) settle();
  endfunction

  virtual function bit byte_on_pins();
    return in_frame;
  endfunction

  virtual function int unsigned pending();
    return tx_q.size();
  endfunction

  protected function void conditions(output bit [5:0] must, output bit [5:0] may);
    int unsigned lo, hi;
    must = '1;
    may  = '0;
    tx_range(lo, hi);
    for (int unsigned occ = lo; occ <= hi; occ++) begin
      merge_flags({TXB, TXF, TXE}, tx_flags(occ, 1'b0), must, may);
      merge_flags({TXB, TXF, TXE}, tx_flags(occ, 1'b1), must, may);
    end
    rx_range(lo, hi);
    for (int unsigned occ = lo; occ <= hi; occ++) begin
      merge_flags({RXA, RXF, RXE}, rx_flags(occ, 1'b0), must, may);
      merge_flags({RXA, RXF, RXE}, rx_flags(occ, 1'b1), must, may);
    end
  endfunction

  protected function void merge_flags(bit [2:0][31:0] index, bit [2:0] flags,
                                      ref bit [5:0] must, ref bit [5:0] may);
    for (int i = 0; i < 3; i++) begin
      must[index[i][2:0]] &= flags[i];
      may[index[i][2:0]]  |= flags[i];
    end
  endfunction

  // Call after every state change
  protected function void track();
    bit [5:0] must, may;
    conditions(must, may);
    ris_may |= may;
    foreach (since[f]) begin
      if (!must[f]) since[f] = NEVER;
      else if (since[f] == NEVER) since[f] = now;
    end
  endfunction

  protected function void latch_flags(int unsigned cycle);
    foreach (since[f])
      if (since[f] != NEVER && cycle >= since[f] + FLAG_CYCLES) ris_must[f] = 1'b1;
  endfunction

  virtual function void ris_range(output bit [5:0] must, output bit [5:0] may);
    must = ris_must;
    may  = ris_may;
  endfunction

  virtual function void saw_ris(bit [5:0] value);
    bit [5:0] must, may;
    conditions(must, may);
    ris_must |= value;                                    // stays set until IC clears it
    ris_may  = value | may;
  endfunction

  virtual function void write(bit [15:0] addr, bit [31:0] data);
    case (addr)
      16'h0004: write_txdata(data[7:0]);
      16'h0008: write_cfg(data[1:0]);
      16'h000c: write_ctrl(data[2:0]);
      16'h0010: begin
        if (data[7:0] < 2) illegal("PR below 2");
        pr = data[7:0];
        sck_changed();
      end
      16'hfe04: rx_thr = data[3:0];
      16'hfe08: if (data[0]) flush_rx();
      16'hfe14: tx_thr = data[3:0];
      16'hfe18: if (data[0]) flush_tx();
      16'hff00: im = data[5:0];
      16'hff0c: clear_flags(data[5:0]);
      16'hff10: begin
        gclk = data[0];
        sck_changed();
      end
      default: ;                                          // read-only registers ignore writes, SI-01
    endcase
    track();
  endfunction

  protected function void write_txdata(bit [7:0] data);
    int unsigned lo, hi;
    if (!gclk) return;                                    // lost, SI-08
    tx_range(lo, hi);
    if (hi == DEPTH && lo != DEPTH) illegal("TXDATA written while the TX FIFO may or may not be full");
    if (lo == DEPTH) return;                              // dropped, SI-10
    tx_q.push_back(data);
    if (tx_q.size() == 1 && !tx_moving) begin
      tx_moving = 1'b1;
      settle_at = now + TAKE_CYCLES;
    end
    check_blind();
  endfunction

  protected function void write_cfg(bit [1:0] data);
    if (data != cfg && (ctrl[0] || in_frame)) illegal("CFG changed while the slave is selected");
    cfg = data;
  endfunction

  protected function void write_ctrl(bit [2:0] data);
    bit restarted = data[1] != ctrl[1];
    if (in_frame && !data[0]) illegal("SS released inside a byte");
    if (blind && data[0]) illegal("SS set while bytes leave unselected");
    if ((in_frame || rx_moving) && data[2] != ctrl[2]) illegal("rx_en changed while a byte arrives");
    ctrl = data;
    if (restarted) sck_changed();
    check_blind();
  endfunction

  protected function void check_blind();
    if (tx_q.size() == 0 || ctrl[1:0] != 2'b10) return;   // enable without SS, SI-07
    if (ctrl[2]) illegal("rx_en set while bytes leave unselected");
    blind = 1'b1;
  endfunction

  protected function void flush_tx();
    if (!gclk || tx_moving || blind) illegal("TX flush while a byte moves");
    while (tx_q.size() > 1) void'(tx_q.pop_back());       // the shift register keeps its byte, SI-09
  endfunction

  protected function void flush_rx();
    if (!gclk || rx_moving || in_frame) illegal("RX flush while a byte moves");
    rx_q.delete();
  endfunction

  protected function void clear_flags(bit [5:0] mask);
    bit [5:0] must, may;
    conditions(must, may);
    ris_must &= ~mask;
    ris_may  &= ~mask;
    foreach (since[f])
      if (mask[f] && must[f]) since[f] = now + 2;         // sets again while the condition holds, SI-04
  endfunction

  // 1 and the expected byte, or 0 when an empty FIFO leaves the read data undefined, SI-06
  virtual function bit read_rxdata(output bit [7:0] data);
    int unsigned lo, hi;
    data = '0;
    if (!gclk) illegal("RXDATA read with the clock gated");
    rx_range(lo, hi);
    if (lo == 0 && hi != 0) illegal("RXDATA read while the RX FIFO may or may not be empty");
    if (lo == 0) return 1'b0;
    data = rx_q.pop_front();
    track();
    return 1'b1;
  endfunction

  virtual function void frame_start();
    settle();                                             // this byte has left the FIFO, the last one arrived
    in_frame      = 1'b1;
    sck_disturbed = 1'b0;
  endfunction

  // Returns 0 when no byte was due
  virtual function bit frame_done(bit [7:0] miso, output bit [7:0] mosi);
    bit due = tx_q.size() > 0;
    mosi     = due ? tx_q.pop_front() : '0;
    in_frame = 1'b0;
    if (ctrl[2] && rx_q.size() < DEPTH) begin             // rx_en; a full FIFO drops the byte, SI-10
      rx_q.push_back(miso);
      rx_moving = 1'b1;
    end
    tx_moving = 1'b1;
    ending    = 1'b1;
    settle_at = sck_runs() ? now + byte_end_cycles() : NEVER;
    track();
    return due;
  endfunction

  // SCK period in system clocks, SI-03
  virtual function int unsigned sck_period();
    return int'(pr) & ~32'd1;
  endfunction

  protected function void illegal(string why);
    `uvm_fatal("REF_STIM", {"stimulus with no defined result: ", why})
  endfunction
endclass

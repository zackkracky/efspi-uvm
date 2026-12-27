// efspi_coverage: functional coverage, sampled from the scoreboard state and the SPI frames
`uvm_analysis_imp_decl(_cov_state)
`uvm_analysis_imp_decl(_cov_frame)

class efspi_coverage extends uvm_component;
  `uvm_component_utils(efspi_coverage)

  typedef enum {X00, XFF, XAA, X55, ONE_HOT, OTHER} pattern_e;
  typedef enum {EMPTY, BELOW, AT, ABOVE, FULL} level_e;   // occupancy against the threshold register
  typedef enum {TXE, TXF, RXE, RXF, TXB, RXA} flag_e;     // bit order in IM, MIS, RIS and IC

  localparam bit [15:0] RX_FLUSH = 16'hfe08, TX_FLUSH = 16'hfe18;
  localparam bit [15:0] IM = 16'hff00, MIS = 16'hff04, RIS = 16'hff08, IC = 16'hff0c;
  localparam int unsigned DEPTH = 16;
  localparam bit [15:0] MAPPED[17] = '{16'h0000, 16'h0004, 16'h0008, 16'h000c, 16'h0010, 16'h0014, 16'hfe00, 16'hfe04,
                                       16'hfe08, 16'hfe10, 16'hfe14, 16'hfe18, IM, MIS, RIS, IC, 16'hff10};

  uvm_analysis_imp_cov_state #(efspi_state, efspi_coverage) state_imp;
  uvm_analysis_imp_cov_frame #(spi_frame, efspi_coverage)   frame_imp;

  // copies, because the publisher may reuse its item
  local bit [7:0]    last_pr;
  local bit          last_rx_en;
  local int unsigned last_tx, last_rx;                    // least occupancy after the last transfer
  local int unsigned frames;                              // bytes seen on the pins since then
  local bit [5:0]    set_flags;                           // flags known to be set in RIS

  // VPLAN SPI-01, SPI-02, REG-03. Modes are numbered {cpol, cpha}.
  covergroup cg_frame with function sample(bit [1:0] mode, pattern_e mosi, pattern_e miso,
                                           bit rx_en, bit [7:0] pr);
    mode:  coverpoint mode {bins mode0 = {0}; bins mode1 = {1}; bins mode2 = {2}; bins mode3 = {3};}
    mosi:  coverpoint mosi;
    miso:  coverpoint miso iff (rx_en);                   // otherwise the byte is dropped, not checked
    rx_en: coverpoint rx_en;
    pr:    coverpoint pr {                                // no bin for 0 and 1: the spec requires PR >= 2
      bins pr_2       = {2};
      bins pr_3       = {3};
      bins pr_4       = {4};
      bins pr_5_15    = {[5:15]};
      bins pr_16_127  = {[16:127]};
      bins pr_128_255 = {[128:255]};
    }
    mode_x_mosi: cross mode, mosi;
    mode_x_miso: cross mode, miso;
  endgroup

  // VPLAN FIFO-01, FIFO-02. Only exact occupancy counts. A threshold counts while its FIFO holds data:
  // writing the register is not enough.
  covergroup cg_fifo with function sample(bit [1:0] mode, level_e tx, bit tx_exact, bit [3:0] tx_thr,
                                          level_e rx, bit rx_exact, bit [3:0] rx_thr);
    mode: coverpoint mode iff (tx_exact || rx_exact)
          {bins mode0 = {0}; bins mode1 = {1}; bins mode2 = {2}; bins mode3 = {3};}
    tx:   coverpoint tx iff (tx_exact);
    rx:   coverpoint rx iff (rx_exact);
    tx_threshold: coverpoint tx_thr iff (tx_exact && tx != EMPTY)
          {bins low = {[0:3]}; bins mid = {[4:11]}; bins high = {[12:15]};}
    rx_threshold: coverpoint rx_thr iff (rx_exact && rx != EMPTY)
          {bins low = {[0:3]}; bins mid = {[4:11]}; bins high = {[12:15]};}
    mode_x_tx: cross mode, tx;
    mode_x_rx: cross mode, rx;
  endgroup

  // VPLAN SPI-03, REG-04. Sampled while a byte waits in the TX FIFO, for the same reason.
  // The third CTRL field is cg_frame.rx_en.
  covergroup cg_ctrl with function sample(bit ss, bit enable, bit gclk);
    ss:     coverpoint ss;
    enable: coverpoint enable;
    gclk:   coverpoint gclk;
  endgroup

  // VPLAN IRQ-01, IRQ-02. Sampled once per flag. Masking or clearing a flag that is not set shows nothing.
  covergroup cg_irq with function sample(flag_e flag, bit write, bit [15:0] addr, bit value,
                                         bit enabled, bit raised);
    ris_set:      coverpoint flag iff (!write && addr == RIS && value);
    ris_clear:    coverpoint flag iff (!write && addr == RIS && !value);
    mis_unmasked: coverpoint flag iff (!write && addr == MIS && value && enabled);
    mis_masked:   coverpoint flag iff (!write && addr == MIS && !value && !enabled && raised);
    ic:           coverpoint flag iff (write && addr == IC && value && raised);
  endgroup

  // VPLAN IRQ-01. Sampled with IM != 0: with every flag masked the line has to be low.
  covergroup cg_irq_line with function sample(bit irq);
    irq: coverpoint irq;
  endgroup

  // VPLAN REG-02, FIFO-03. Access per SPEC_ISSUES SI-01: read-only registers have no write bin and
  // write-only registers no read bin (reads return a fixed value, SI-06).
  covergroup cg_reg with function sample(bit write, bit [15:0] addr, bit flushed);
    read: coverpoint addr iff (!write) {
      bins rxdata       = {16'h0000};
      bins cfg          = {16'h0008};
      bins ctrl         = {16'h000c};
      bins pr           = {16'h0010};
      bins status       = {16'h0014};
      bins rx_level     = {16'hfe00};
      bins rx_threshold = {16'hfe04};
      bins tx_level     = {16'hfe10};
      bins tx_threshold = {16'hfe14};
      bins im           = {16'hff00};
      bins mis          = {MIS};
      bins ris          = {RIS};
      bins gclk         = {16'hff10};
    }
    write: coverpoint addr iff (write) {
      bins txdata       = {16'h0004};
      bins cfg          = {16'h0008};
      bins ctrl         = {16'h000c};
      bins pr           = {16'h0010};
      bins rx_threshold = {16'hfe04};
      bins rx_flush     = {RX_FLUSH};
      bins tx_threshold = {16'hfe14};
      bins tx_flush     = {TX_FLUSH};
      bins im           = {16'hff00};
      bins ic           = {IC};
      bins gclk         = {16'hff10};
    }
    flush: coverpoint addr iff (flushed) {bins rx = {RX_FLUSH}; bins tx = {TX_FLUSH};}
  endgroup

  // VPLAN RST-01. Every kind of state a reset can interrupt.
  covergroup cg_reset with function sample(bit on_pins, bit tx_held, bit rx_held, bit flag_enabled);
    on_pins:      coverpoint on_pins;
    tx_held:      coverpoint tx_held;
    rx_held:      coverpoint rx_held;
    flag_enabled: coverpoint flag_enabled {bins yes = {1};}
  endgroup

  // VPLAN REG-05. Writes to addresses that are not in the register map, by region.
  covergroup cg_unmapped with function sample(bit [15:0] addr);
    write: coverpoint addr[15:8] {bins core = {8'h00}; bins fifo = {8'hfe}; bins irq = {8'hff}; bins other = default;}
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    state_imp   = new("state_imp", this);
    frame_imp   = new("frame_imp", this);
    cg_frame    = new;
    cg_fifo     = new;
    cg_ctrl     = new;
    cg_irq      = new;
    cg_irq_line = new;
    cg_reg      = new;
    cg_reset    = new;
    cg_unmapped = new;
  endfunction

  static function pattern_e pattern(bit [7:0] data);
    case (data)
      8'h00:   return X00;
      8'hff:   return XFF;
      8'haa:   return XAA;
      8'h55:   return X55;
      default: return $onehot(data) ? ONE_HOT : OTHER;
    endcase
  endfunction

  static function level_e level(int unsigned n, bit [3:0] threshold);
    if (n == 0)              return EMPTY;
    if (n == DEPTH)          return FULL;
    if (n < 32'(threshold))  return BELOW;
    if (n == 32'(threshold)) return AT;
    return ABOVE;
  endfunction

  // Did the FIFO hold data when this flush arrived? The state shows the FIFO after it, so start from the
  // transfer before. RX only drains through the bus. TX may have lost one byte per byte seen since; the
  // byte in the shift register is not part of the occupancy (SI-09).
  local function bit held(bit [15:0] addr);
    return addr == RX_FLUSH ? last_rx != 0 : last_tx > frames;
  endfunction

  local function void sample_reset(efspi_state t);
    cg_reset.sample(t.on_pins, t.tx_lo != 0, t.rx_lo != 0, t.im != 0);
    set_flags  = '0;
    last_tx    = 0;
    last_rx    = 0;
    last_rx_en = 1'b0;
    last_pr    = 8'd2;
    frames     = 0;
  endfunction

  function void write_cov_state(efspi_state t);
    bit [1:0] mode = {t.mode[0], t.mode[1]};
    bit       flushed;
    if (t.in_reset) begin
      sample_reset(t);
      return;
    end
    if (t.write && !(t.addr inside {MAPPED})) cg_unmapped.sample(t.addr);
    flushed = t.write && t.addr inside {RX_FLUSH, TX_FLUSH} && t.data[0] && t.gclk && held(t.addr);

    cg_reg.sample(t.write, t.addr, flushed);
    cg_fifo.sample(mode, level(t.tx_lo, t.tx_thr), t.tx_lo == t.tx_hi, t.tx_thr,
                   level(t.rx_lo, t.rx_thr), t.rx_lo == t.rx_hi, t.rx_thr);
    if (t.tx_lo != 0) cg_ctrl.sample(t.ctrl[0], t.ctrl[1], t.gclk);
    if (!t.write && t.im != 0) cg_irq_line.sample(t.irq); // irq is from before a write, IM from after it
    foreach (set_flags[i])
      cg_irq.sample(flag_e'(i), t.write, t.addr, t.data[i], t.im[i], set_flags[i]);

    if (t.write && t.addr == IC)        set_flags &= ~t.data[5:0];
    else if (!t.write && t.addr == RIS) set_flags = t.data[5:0];
    last_pr    = t.pr;
    last_rx_en = t.ctrl[2];
    last_tx    = t.tx_lo;
    last_rx    = t.rx_lo;
    frames     = 0;
  endfunction

  function void write_cov_frame(spi_frame t);
    frames++;
    cg_frame.sample({t.cpol, t.cpha}, pattern(t.mosi), pattern(t.miso), last_rx_en, last_pr);
  endfunction
endclass

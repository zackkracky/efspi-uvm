// spi_monitor: rebuilds bytes from the pins, one sample per PCLK, and checks the SPI protocol
class spi_monitor extends uvm_monitor;
  `uvm_component_utils(spi_monitor)

  spi_agent_cfg                  cfg;
  uvm_analysis_port #(spi_frame) start_ap;                // first sampling edge of a byte, only bit 7 valid
  uvm_analysis_port #(spi_frame) frame_ap;                // byte complete
  uvm_analysis_port #(spi_pins_t) pins_ap;                // every clock

  local bit          csb_q = 1'b1;                        // previous sample
  local bit          sclk_q, mosi_q, miso_q;
  local int unsigned n_bits;                              // sampled so far in this byte
  local bit [7:0]    mosi, miso;
  local int unsigned period;
  local int unsigned last_cycle;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    start_ap = new("start_ap", this);
    frame_ap = new("frame_ap", this);
    pins_ap  = new("pins_ap", this);
  endfunction

  virtual task run_phase(uvm_phase phase);
    virtual spi_if vif = cfg.vif;
    forever begin
      @(vif.mon_cb);
      if (vif.presetn) begin
        pins_ap.write('{csb: vif.mon_cb.csb, cycle: vif.mon_cb.cycle});
        step(vif.mon_cb.csb, vif.mon_cb.sclk, vif.mon_cb.mosi, vif.mon_cb.cycle);
        csb_q  = vif.mon_cb.csb;
        sclk_q = vif.mon_cb.sclk;
        mosi_q = vif.mon_cb.mosi;
        miso_q = vif.mon_cb.miso;
      end else begin                                      // a reset ends a byte without an error
        csb_q  = 1'b1;
        n_bits = 0;
      end
    end
  endtask

  // Compare this sample with the previous one
  local function void step(bit csb, bit sclk, bit mosi_now, int unsigned cycle);
    if (csb) begin
      if (n_bits != 0)
        `uvm_error("SPI_PARTIAL", $sformatf("csb rose after %0d bits, cycle %0d", n_bits, cycle))
      n_bits = 0;
    end else if (csb_q) begin
      if (sclk != cfg.cpol)
        `uvm_error("SPI_IDLE", $sformatf("SCK is %0d at csb fall, cpol %0d, cycle %0d", sclk, cfg.cpol, cycle))
    end else if (sclk != sclk_q && sclk == cfg.sample_level()) begin
      if (mosi_now != mosi_q)
        `uvm_error("SPI_HOLD", $sformatf("MOSI changed at the sampling edge of bit %0d, cycle %0d",
                                         7 - n_bits, cycle))
      sample_bit(cycle);
    end else if (holds_data(sclk) && mosi_now != mosi_q) begin
      `uvm_error("SPI_HOLD", $sformatf("MOSI changed before the shift edge, cycle %0d", cycle))
    end
  endfunction

  // Between the sampling edge and the shift edge MOSI has to stay. With cpha = 1 SCK also rests at this
  // level between bytes, where the next byte may appear.
  local function bit holds_data(bit sclk);
    return sclk == sclk_q && sclk == cfg.sample_level() && (n_bits != 0 || !cfg.cpha);
  endfunction

  // Both ends latch the value from before the edge, so take the previous sample
  local function void sample_bit(int unsigned cycle);
    if (n_bits == 0) begin
      mosi   = '0;
      miso   = '0;
      period = 0;
    end else if (n_bits == 1) begin
      period = cycle - last_cycle;
    end else if (cycle - last_cycle != period) begin
      period = 0;                                         // stays 0: no interval is 0
    end
    mosi[3'(7 - n_bits)] = mosi_q;
    miso[3'(7 - n_bits)] = miso_q;
    last_cycle = cycle;
    n_bits++;
    if (n_bits == 1) start_ap.write(snapshot());
    if (n_bits == 8) begin
      frame_ap.write(snapshot());
      n_bits = 0;
    end
  endfunction

  local function spi_frame snapshot();
    spi_frame frame = spi_frame::type_id::create("frame");
    frame.mosi       = mosi;
    frame.miso       = miso;
    frame.cpol       = cfg.cpol;
    frame.cpha       = cfg.cpha;
    frame.sck_period = period;
    frame.cycle      = last_cycle;
    return frame;
  endfunction
endclass

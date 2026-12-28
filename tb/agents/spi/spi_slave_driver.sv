// spi_slave_driver: ideal SPI slave; MISO follows SCK and csb, bytes come from the sequencer
class spi_slave_driver extends uvm_driver #(spi_slave_item);
  `uvm_component_utils(spi_slave_driver)

  spi_agent_cfg cfg;

  local mailbox #(bit [7:0]) ahead;                       // fetched early: SCK never waits for the sequencer
  local bit [7:0]            data;                        // byte on the wire
  local int unsigned         left;                        // its bits not yet put on MISO
  local bit                  used = 1'b1;                 // the controller has sampled at least one bit of it

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ahead = new(1);
  endfunction

  virtual task run_phase(uvm_phase phase);
    fork
      fetch();
      respond();
    join
  endtask

  local task fetch();
    forever begin
      seq_item_port.get(req);                             // not held open: a sequence can be killed any time
      ahead.put(req.data);                                // blocks while the previous byte is still waiting
    end
  endtask

  local task respond();
    virtual spi_if vif = cfg.vif;
    bit            selected = 1'b0;
    wait (!vif.presetn);                                  // pins are random before the first reset
    forever begin
      @(vif.csb or vif.sclk or vif.presetn);
      if (vif.csb || !vif.presetn) begin
        selected = 1'b0;
        left     = used ? 0 : 8;                          // drop a byte cut short, keep one never sampled
      end else if (!selected) begin                       // an SCK edge in the same clock belongs to no frame
        selected = 1'b1;
        if (!cfg.cpha) shift_out();
      end else if (vif.sclk == cfg.sample_level()) begin
        used = 1'b1;
      end else begin
        shift_out();
      end
    end
  endtask

  // Next bit on MISO; the next byte follows the last bit without a gap
  local function void shift_out();
    if (left == 0) begin
      if (ahead.try_get(data) == 0) begin
        data = 8'h00;
        `uvm_warning("SPI_NODATA", "no byte from the sequencer, sending 00")
      end
      left = 8;
      used = 1'b0;
    end
    left--;
    cfg.vif.miso <= data[left[2:0]];
  endfunction
endclass

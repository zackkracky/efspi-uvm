// efspi_state: one APB transfer and the model state after it, for coverage
class efspi_state extends uvm_sequence_item;
  bit          write;
  bit [15:0]   addr;
  bit [31:0]   data;
  bit [1:0]    mode;                                      // {cpha, cpol}
  bit [7:0]    pr;
  bit [2:0]    ctrl;                                      // {rx_en, enable, SS}
  bit          gclk;
  int unsigned tx_lo, tx_hi, rx_lo, rx_hi;                // possible FIFO occupancy, 0..16
  bit [3:0]    tx_thr, rx_thr;
  bit [5:0]    im;                                        // TXE, TXF, RXE, RXF, TXB, RXA from bit 0
  bit          irq;
  bit          in_reset;                                  // no transfer: a reset hit this state
  bit          on_pins;                                   // a byte was moving on MOSI and MISO

  `uvm_object_utils(efspi_state)

  function new(string name = "efspi_state");
    super.new(name);
  endfunction
endclass

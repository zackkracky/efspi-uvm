// spi_frame: one byte in each direction, as the monitor saw it on the pins
class spi_frame extends uvm_sequence_item;
  `uvm_object_utils(spi_frame)

  // "= 0": lint does not see a write through a handle, docs/TOOL_GAPS.md row 11
  bit [7:0]    mosi       = '0;                           // value just before each sampling edge, MSB first
  bit [7:0]    miso       = '0;
  bit          cpol       = 1'b0;                         // mode it was decoded with
  bit          cpha       = 1'b0;
  int unsigned sck_period = 0;                            // PCLK cycles between sampling edges, 0 = uneven
  int unsigned cycle      = 0;                            // spi_if.cycle when the last sampling edge was seen

  function new(string name = "spi_frame");
    super.new(name);
  endfunction

  virtual function string convert2string();
    return $sformatf("mosi %02h miso %02h cpol %0d cpha %0d period %0d cycle %0d",
                     mosi, miso, cpol, cpha, sck_period, cycle);
  endfunction
endclass

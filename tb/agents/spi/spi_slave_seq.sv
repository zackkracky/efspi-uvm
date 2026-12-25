// spi_slave_seq: endless MISO data, one byte per item, a quarter of them corner values, after the bytes in `fixed`
class spi_slave_seq extends uvm_sequence #(spi_slave_item);
  `uvm_object_utils(spi_slave_seq)

  localparam bit [7:0] CORNER[4] = '{8'h00, 8'hFF, 8'hAA, 8'h55};

  bit [7:0] fixed[$];                                     // sent first, in order; fill it before start()

  function new(string name = "spi_slave_seq");
    super.new(name);
  endfunction

  virtual task body();
    forever begin
      req = spi_slave_item::type_id::create("req");
      start_item(req);
      if (req.randomize() == 0) `uvm_fatal("RAND", "spi_slave_item did not randomize")
      if ($urandom_range(3) == 0) req.data = CORNER[$urandom_range(3)];
      if (fixed.size() != 0) req.data = fixed.pop_front();
      finish_item(req);
    end
  endtask
endclass

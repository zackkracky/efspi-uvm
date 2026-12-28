// spi_slave_item: one byte the slave returns on MISO
class spi_slave_item extends uvm_sequence_item;
  `uvm_object_utils(spi_slave_item)

  rand bit [7:0] data;

  function new(string name = "spi_slave_item");
    super.new(name);
  endfunction

  virtual function string convert2string();
    return $sformatf("data %02h", data);
  endfunction
endclass

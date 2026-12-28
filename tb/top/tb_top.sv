// tb_top: clock, reset, DUT and the two interfaces; everything else is UVM
`timescale 1ns / 1ps
`default_nettype none

module tb_top;
  import uvm_pkg::*;
  import efspi_test_pkg::*;

  localparam int unsigned RESET_CYCLES = 5;

  logic pclk;
  logic presetn;

  initial begin
    pclk = 1'b0;
    forever #5 pclk = ~pclk;
  end

  initial begin
    presetn = 1'b1;                                       // high first: the reset needs a falling edge
    forever begin
      #1 presetn = 1'b0;                                  // docs/TOOL_GAPS.md row 9
      repeat (RESET_CYCLES) @(posedge pclk);
      #1 presetn = 1'b1;
      do @(posedge pclk); while (!u_apb_if.reset_req);
    end
  end

  apb_if u_apb_if (.pclk, .presetn);
  spi_if u_spi_if (.pclk, .presetn);

  EF_SPI_APB u_dut (
    .PCLK(pclk),
    .PRESETn(presetn),
    .PSEL(u_apb_if.psel),
    .PENABLE(u_apb_if.penable),
    .PWRITE(u_apb_if.pwrite),
    .PADDR(u_apb_if.paddr),
    .PWDATA(u_apb_if.pwdata),
    .PRDATA(u_apb_if.prdata),
    .PREADY(u_apb_if.pready),
    .IRQ(u_apb_if.irq),
    .csb(u_spi_if.csb),
    .sclk(u_spi_if.sclk),
    .mosi(u_spi_if.mosi),
    .miso(u_spi_if.miso)
  );

  initial begin
    uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top", "apb_vif", u_apb_if);
    uvm_config_db#(virtual spi_if)::set(null, "uvm_test_top", "spi_vif", u_spi_if);
    run_test();                                           // +UVM_TESTNAME
  end
endmodule

`default_nettype wire

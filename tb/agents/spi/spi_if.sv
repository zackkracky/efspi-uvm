// spi_if: SPI pins of the controller, sampled on PCLK because SCK is derived from it
`default_nettype none

/* verilator lint_off UNUSEDSIGNAL */                      // docs/TOOL_GAPS.md row 6
/* verilator lint_off UNDRIVEN */
interface spi_if (
  input wire logic pclk,
  input wire logic presetn
);
  logic        csb;
  logic        sclk;
  logic        mosi;
  logic        miso;                                      // driven by the slave driver on SCK edges
  int unsigned cycle;                                     // same count as apb_if.cycle

  initial cycle = 0;
  always @(posedge pclk) cycle <= cycle + 1;

  clocking mon_cb @(posedge pclk);
    default input #1step;
    input csb, sclk, mosi, miso, cycle;
  endclocking

  modport drv (input csb, sclk, presetn, output miso);
  modport mon (clocking mon_cb, input presetn);
endinterface
/* verilator lint_on UNDRIVEN */
/* verilator lint_on UNUSEDSIGNAL */

`default_nettype wire

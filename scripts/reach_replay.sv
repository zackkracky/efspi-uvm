// reach_replay: drives EF_SPI_APB with recorded inputs and writes its outputs, for scripts/reach.py
`timescale 1ps/1ps
`default_nettype none

module reach_replay;
  reg         PCLK, PRESETn, PSEL, PENABLE, PWRITE, miso;
  reg  [31:0] PADDR, PWDATA;
  wire [31:0] PRDATA;
  wire        PREADY, IRQ, mosi, csb, sclk;

  EF_SPI_APB dut (.*);

  // read data counts in the half cycle before the edge that samples it
  wire [31:0] read = PSEL & PENABLE & ~PWRITE & ~PCLK ? PRDATA : 0;

  reg [69:0]    inputs;
  reg [63:0]    at;
  reg [8*512:1] in_name, out_name;
  integer       in, out;

  initial begin
    if (!$value$plusargs("IN=%s", in_name) || !$value$plusargs("OUT=%s", out_name)) $fatal(1, "IN and OUT needed");
    in  = $fopen(in_name, "r");
    out = $fopen(out_name, "w");
    while ($fscanf(in, "%d %b", at, inputs) == 2) begin
      if (at > $time) #(at - $time);
      else #0;                                            // same time: the design sees the earlier change first
      {PCLK, PRESETn, PSEL, PENABLE, PWRITE, PADDR, PWDATA, miso} = inputs;
      $fstrobe(out, "%0t %b %b %b %b %h", $time, IRQ, mosi, csb, sclk, read);
    end
    #1 $finish;
  end
endmodule

`default_nettype wire

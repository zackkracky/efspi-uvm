// dut_repro: standalone reproductions of suspected EF_SPI_APB bugs; no UVM, runs on Icarus
// One +CASE per run. Prints "expected" from the spec, "got" from the bus or pins, then a verdict.
`timescale 1ns / 1ps
`default_nettype none

module dut_repro;
  localparam logic [31:0] RXDATA = 32'h0000, TXDATA = 32'h0004, CFG = 32'h0008, CTRL = 32'h000c;
  localparam logic [31:0] PR = 32'h0010, STATUS = 32'h0014, RX_LEVEL = 32'hfe00;
  localparam logic [31:0] RX_THR = 32'hfe04, TX_LEVEL = 32'hfe10, TX_THR = 32'hfe14;
  localparam logic [31:0] RIS = 32'hff08, IC = 32'hff0c, GCLK = 32'hff10;
  localparam logic [31:0] CTRL_ON = 32'h7;                // SS, enable, rx_en

  logic        pclk;
  logic        presetn;
  logic        psel, penable, pwrite;
  logic [31:0] paddr, pwdata;
  wire  [31:0] prdata;
  wire         pready, irq, mosi, csb, sclk;
  logic        miso;

  EF_SPI_APB u_dut (
    .PCLK(pclk), .PRESETn(presetn), .PWRITE(pwrite), .PWDATA(pwdata), .PADDR(paddr),
    .PENABLE(penable), .PSEL(psel), .PREADY(pready), .PRDATA(prdata), .IRQ(irq),
    .miso(miso), .mosi(mosi), .csb(csb), .sclk(sclk)
  );

  initial pclk = 1'b0;
  always #5 pclk = ~pclk;

  // Ideal SPI slave: CPHA=0 shifts on the trailing edge, CPHA=1 on the leading edge
  logic       cpol, cpha;
  logic [7:0] slave_byte;                                 // repeated for every byte
  int         tx_bit;
  logic [7:0] seen_mosi;                                  // MOSI on the first 8 sampling edges
  int         n_sample;

  wire #1 mosi_pre = mosi;                                // value before the edge: no race if MOSI moves on it
  wire sample_level = (cpol == cpha);                     // sclk value just after the sampling edge

  always @(negedge csb) begin
    tx_bit = 7;
    if (!cpha) miso <= #1 slave_byte[7];
  end

  always @(sclk) if (presetn && !csb) begin
    if (sclk == sample_level) begin
      if (n_sample < 8) seen_mosi = {seen_mosi[6:0], mosi_pre};  // a slave frames on the first 8 edges
      n_sample++;
    end else begin
      if (cpha) begin
        miso  <= #1 slave_byte[tx_bit];
        tx_bit = (tx_bit == 0) ? 7 : tx_bit - 1;
      end else begin
        tx_bit = (tx_bit == 0) ? 7 : tx_bit - 1;
        miso  <= #1 slave_byte[tx_bit];
      end
    end
  end

  task automatic apb_write(input logic [31:0] addr, input logic [31:0] data);
    @(posedge pclk); #1;
    psel = 1'b1; pwrite = 1'b1; paddr = addr; pwdata = data; penable = 1'b0;
    @(posedge pclk); #1 penable = 1'b1;
    @(posedge pclk); #1 psel = 1'b0; penable = 1'b0; pwrite = 1'b0;
  endtask

  task automatic apb_read(input logic [31:0] addr, output logic [31:0] data);
    @(posedge pclk); #1;
    psel = 1'b1; pwrite = 1'b0; paddr = addr; penable = 1'b0;
    @(posedge pclk); #1 penable = 1'b1;
    @(negedge pclk) data = prdata;
    @(posedge pclk); #1 psel = 1'b0; penable = 1'b0;
  endtask

  task automatic reset_dut(input logic pol, input logic pha, input logic [7:0] sbyte);
    presetn = 1'b1; #1;                                   // 2-state simulators need a real falling edge
    presetn = 1'b0; psel = 1'b0; penable = 1'b0; pwrite = 1'b0; paddr = '0; pwdata = '0;
    miso = 1'b0; cpol = pol; cpha = pha; slave_byte = sbyte;
    repeat (3) @(posedge pclk);
    #1 presetn = 1'b1;
    seen_mosi = '0; n_sample = 0;
    apb_write(GCLK, 32'h1);
    apb_write(CFG, {30'b0, pha, pol});
  endtask

  // Wait for TX empty and not busy, bounded
  task automatic wait_idle();
    logic [31:0] st;
    int          n = 0;
    do begin
      apb_read(STATUS, st);
      n++;
    end while ((!st[0] || st[6]) && n < 5000);
    if (n >= 5000) $fatal(1, "dut_repro: transfer did not finish");
    repeat (4) @(posedge pclk);
  endtask

  int bad = 0;                                            // mismatches against the spec

  task automatic expect_eq(input string what, input logic [31:0] exp, input logic [31:0] got);
    if (exp !== got) bad++;
    $display("  %-46s expected %0h  got %0h  %s", what, exp, got, (exp === got) ? "ok" : "MISMATCH");
  endtask

  // Send one byte per mode; settle=1 leaves enable on for 600 clocks first, SS released
  task automatic one_byte(input logic pol, input logic pha, input int pr, input bit settle);
    logic [31:0] rx;
    string       tag;
    reset_dut(pol, pha, 8'h96);
    apb_write(PR, pr);
    if (settle) begin
      apb_write(CTRL, 32'h6);                             // enable, rx_en; SS released
      repeat (600) @(posedge pclk);
    end
    apb_write(CTRL, CTRL_ON);
    apb_write(TXDATA, 32'ha5);
    wait_idle();
    apb_read(RXDATA, rx);
    tag = $sformatf("cpol=%0d cpha=%0d pr=%0d %s", pol, pha, pr, settle ? "settled" : "direct");
    expect_eq({tag, " MOSI"}, 32'ha5, {24'b0, seen_mosi});
    expect_eq({tag, " RXDATA"}, 32'h96, rx);
    expect_eq({tag, " sampling edges"}, 32'd8, n_sample);
  endtask

  // Received byte when RXDATA is read k clocks into the transfer, FIFO still empty
  task automatic rx_collision();
    logic [31:0] rx, level;
    int          lost = 0, at = -1;
    for (int k = 0; k < 80; k++) begin
      reset_dut(1'b0, 1'b0, 8'(k + 1));                   // new value per offset: FIFO memory survives reset
      apb_write(PR, 32'h4);
      apb_write(CTRL, 32'h6);
      repeat (600) @(posedge pclk);
      apb_write(CTRL, CTRL_ON);
      apb_write(TXDATA, 32'h00);
      repeat (k) @(posedge pclk);
      apb_read(RXDATA, rx);
      wait_idle();
      apb_read(RX_LEVEL, level);
      if (level == 0 && rx[7:0] !== 8'(k + 1)) begin lost++; at = k; end
    end
    $display("  80 read offsets, byte neither returned nor queued at %0d (last offset %0d)", lost, at);
    expect_eq("offsets that lose the byte", 32'd0, lost);
  endtask

  task automatic tx_full_level();
    logic [31:0] st, level;
    reset_dut(1'b0, 1'b0, 8'h00);
    apb_write(TX_THR, 32'h8);                             // enable stays 0: one byte leaves for the shifter
    for (int i = 0; i < 16; i++) apb_write(TXDATA, i);
    apb_read(TX_LEVEL, level); apb_read(STATUS, st);
    expect_eq("15 queued: TX level", 32'd15, level);
    expect_eq("15 queued: TX_B (level < 8)", 32'd0, {31'b0, st[4]});
    apb_write(TXDATA, 32'h10);
    apb_read(TX_LEVEL, level); apb_read(STATUS, st);
    expect_eq("16 queued: TX_F", 32'd1, {31'b0, st[1]});
    expect_eq("16 queued: TX level", 32'd16, level);
    expect_eq("16 queued: TX_B (level < 8)", 32'd0, {31'b0, st[4]});
  endtask

  task automatic rx_full_level();
    logic [31:0] st, level;
    reset_dut(1'b1, 1'b1, 8'h5a);
    apb_write(PR, 32'h4);
    apb_write(RX_THR, 32'h8);
    apb_write(CTRL, CTRL_ON);
    for (int i = 0; i < 15; i++) begin apb_write(TXDATA, i); wait_idle(); end
    apb_read(RX_LEVEL, level); apb_read(STATUS, st);
    expect_eq("15 received: RX level", 32'd15, level);
    expect_eq("15 received: RX_A (level > 8)", 32'd1, {31'b0, st[5]});
    apb_write(TXDATA, 32'h0f); wait_idle();
    apb_read(RX_LEVEL, level); apb_read(STATUS, st);
    expect_eq("16 received: RX_F", 32'd1, {31'b0, st[3]});
    expect_eq("16 received: RX level", 32'd16, level);
    expect_eq("16 received: RX_A (level > 8)", 32'd1, {31'b0, st[5]});
  endtask

  // SCK period in system clocks, measured between sampling edges of one byte
  task automatic sck_period(input int pr);
    time t0, t1;
    reset_dut(1'b0, 1'b0, 8'h00);
    apb_write(PR, pr);
    apb_write(CTRL, CTRL_ON);
    apb_write(TXDATA, 32'h00);
    @(posedge sclk) t0 = $time;
    @(posedge sclk) t1 = $time;
    expect_eq($sformatf("PR=%0d: SCK period in clocks", pr), pr, 32'((t1 - t0) / 10));
  endtask

  // Reset values, read-back and interrupt flag behaviour behind docs/SPEC_ISSUES.md
  task automatic regs();
    logic [31:0] rd;
    reset_dut(1'b0, 1'b0, 8'h00);
    apb_read(STATUS, rd);     expect_eq("STATUS after reset (table: 0)", 32'h0, rd);
    apb_read(RIS, rd);        expect_eq("RIS after reset (table: 0)", 32'h0, rd);
    apb_write(CFG, 32'h3);
    apb_read(CFG, rd);        expect_eq("CFG read back (mode w)", 32'h3, rd);
    apb_read(TXDATA, rd);     expect_eq("TXDATA read (mode w, table: 0)", 32'h0, rd);
    apb_read(IC, rd);         expect_eq("IC read (mode w, table: 0)", 32'h0, rd);
    apb_write(RIS, 32'h3f);
    apb_read(RIS, rd);        expect_eq("RIS after writing 3f (mode w)", 32'h5, rd);
    apb_write(IC, 32'h1);
    repeat (4) @(posedge pclk);
    apb_read(RIS, rd);        expect_eq("RIS.TXE after IC, TX still empty", 32'h0, {31'b0, rd[0]});
    apb_write(TXDATA, 32'h1); apb_write(TXDATA, 32'h2);   // enable=0: one byte stays queued
    apb_read(STATUS, rd);     expect_eq("STATUS.TX_E with a byte queued", 32'h0, {31'b0, rd[0]});
    apb_read(RIS, rd);        expect_eq("RIS.TXE with a byte queued", 32'h0, {31'b0, rd[0]});
    apb_write(IC, 32'h1);
    repeat (4) @(posedge pclk);
    apb_read(RIS, rd);        expect_eq("RIS.TXE after IC, TX not empty", 32'h0, {31'b0, rd[0]});
  endtask

  // Spec silent: no expected value, only what the DUT does
  task automatic unspecified();
    logic [31:0] rd;
    reset_dut(1'b0, 1'b0, 8'h00);
    apb_write(GCLK, 32'h0);
    apb_write(TXDATA, 32'ha5);
    apb_write(GCLK, 32'h1);
    apb_read(STATUS, rd);                                 // enable=0: a stored byte would sit in the shifter
    $display("  TXDATA written with GCLK=0: TX_E %0d, busy %0d", rd[0], rd[6]);
    reset_dut(1'b1, 1'b1, 8'h00);
    apb_write(PR, 32'h4);
    apb_write(CTRL, 32'h2);                               // enable, SS released
    apb_write(TXDATA, 32'ha5);
    wait_idle();
    apb_read(TX_LEVEL, rd);
    $display("  TXDATA written with SS=0, enable=1: TX level afterwards %0d, edges with csb low %0d", rd, n_sample);
  endtask

  string which, vcd;
  initial begin
    if ($value$plusargs("VCD=%s", vcd)) begin             // for scripts/waveform.py
      $dumpfile(vcd);
      $dumpvars(0, dut_repro);
    end
    if (!$value$plusargs("CASE=%s", which)) $fatal(1, "dut_repro: +CASE=<name> missing");
    $display("case %s", which);
    if (which == "sck_idle") begin                        // PR=4 keeps the prescaler bug out of the way
      one_byte(1'b0, 1'b0, 4, 1'b1); one_byte(1'b0, 1'b0, 4, 1'b0);
      one_byte(1'b0, 1'b1, 4, 1'b1); one_byte(1'b0, 1'b1, 4, 1'b0);
      one_byte(1'b1, 1'b0, 4, 1'b0); one_byte(1'b1, 1'b1, 4, 1'b0);
    end else if (which == "pr_min") begin
      for (int m = 0; m < 4; m++)
        for (int p = 2; p <= 5; p++) one_byte(m[0], m[1], p, 1'b1);
    end else if (which == "rx_collision") rx_collision();
    else if (which == "tx_full") tx_full_level();
    else if (which == "rx_full") rx_full_level();
    else if (which == "pr_odd") begin
      for (int p = 2; p <= 9; p++) sck_period(p);
    end else if (which == "regs") regs();
    else if (which == "unspecified") unspecified();
    else $fatal(1, "dut_repro: unknown case %s", which);
    $display("%s: %0d mismatches against the spec", which, bad);
    $finish;
  end
endmodule

`default_nettype wire

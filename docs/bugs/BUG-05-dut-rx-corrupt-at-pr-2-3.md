# BUG-05: received bytes are corrupted at PR = 2 and PR = 3, and PR = 2 is the reset value

| Field | Value |
|---|---|
| ID | BUG-05 |
| Date found | 2026-12-25 |
| Class | DUT bug |
| Status | confirmed (simulation and code path) |
| Severity | high: every received byte is wrong in all four modes at the default prescaler |
| Where | `dut/EF_SPI/hdl/rtl/spi_master.v:242-244` |
| Found by | code review, then `make repro CASE=pr_min` |
| Upstream issue | none |

## Summary

The master registers MISO once (`dout_s`) and shifts in that registered copy on the sampling edge.
At PR = 2 and 3 half an SCK period is one system clock, so the copy still holds the previous bit.
Each received byte comes out one bit late.

## Expected

README.md at 33584f0, register table, PR: `SPI clock Prescaler; should have a value >= 2`. The
reset value in the same row is `0x00000002`. A slave that changes MISO on the shift edge must be
read correctly at every PR >= 2.

## Actual

Slave byte 0x96, one transfer after reset, SCK already at its idle level:

| PR | CPHA = 0 | CPHA = 1 |
|---|---|---|
| 2 | 0xcb | 0x4b |
| 3 | 0xcb | 0x4b |
| 4 | 0x96 | 0x96 |
| 5 | 0x96 | 0x96 |

CPOL makes no difference. MOSI is correct in all 16 combinations. 0x96 shifted right by one is
0x4b; the top bit is whatever MISO held before the byte.

## Evidence

```verilog
// spi_master.v:242-245
         dout_s <= dout;
         if(shift) begin
            datao <= { datao[DATA_WIDTH-2:0], dout_s };
```

![dout_s is one clock behind MISO](../img/bug05-miso-one-bit-late.png)

- The header of the same file says `'clk_divider' must be at least 4` (`spi_master.v:39`). That
  limit did not reach README.md, EF_SPI.yaml or EF_SPI.pdf, which all say 2.
- `pr_min` gives 8 mismatches out of 48 checks, identical on Icarus Verilog 12.0 and Verilator
  5.054, with and without `CLKG_GENERIC`.
- The vendor testbench shows the same fault once its slave drives MISO on the shift edge (BUG-09):
  MISO_stress_test, seed 1, fails at PR = 2 and passes at PR = 4.

## Reproduce

```bash
make repro CASE=pr_min
```

## Impact

Any driver that leaves PR at its reset value receives wrong data. For this repository: VPLAN SPI-02
and REG-03.

## Resolution

Nothing changes in `dut/`. The reference model follows the spec, so PR = 2 and 3 must show up as
mismatches; regressions that need a clean RX path use PR >= 4 and cite this entry, and `bug05_test`
passes only while every wrong byte is exactly one bit late (`SB_RXLATE`). Worth filing upstream.

## Cross-references

VPLAN REG-03, SPI-02; SPEC_ISSUES SI-03 (odd PR values); BUG-09 (why the vendor testbench passes).

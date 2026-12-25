# BUG-09: vendor SPI driver changes MISO on the sampling edge, which hides BUG-05

| Field | Value |
|---|---|
| ID | BUG-09 |
| Date found | 2026-12-25 |
| Class | TB bug (vendor) |
| Status | confirmed (simulation and code path) |
| Severity | high: the vendor testbench cannot see RX corruption at the default prescaler |
| Where | `verify/uvm-python/spi_agent/spi_driver.py:31-35` at EF_SPI 33584f0 |
| Found by | code review: the edge does not match the mode table in the same file |
| Upstream issue | none |

## Summary

The vendor SPI slave drives the next MISO bit on the edge where the master samples, in modes 0, 2
and 3. Each bit is therefore stable half a period earlier than a real slave would provide it, which
is just enough for the DUT's late sampling at PR = 2 to read the right value.

## Expected

The mode table in `spi_driver.py` itself: mode 0 shifts out on falling SCLK, mode 1 on rising,
mode 2 on rising, mode 3 on falling.

## Actual

```python
# spi_driver.py:31-35
    async def driving_edge(self):
        if self.cpol_val == self.cpha_val or self.cpha_val == 1:
            await RisingEdge(self.vif.SCK)
        else:
            await FallingEdge(self.vif.SCK)
```

Modes 0 and 3 get rising and mode 2 gets falling, the opposite of the table. Only mode 1 matches,
and the configuration sequence leaves mode 1 out (BUG-10).

## Evidence

MISO_stress_test, seed 1, `-DCLKG_GENERIC`, on a scratch copy of the pinned vendor tree with only
the edge condition, CFG and PR changed. Icarus Verilog 12.0, cocotb 1.9.2, uvm-python 0.4.0. The
vendor base test stops a run at 3 errors.

| Driver edge | Mode | PR | Result |
|---|---|---|---|
| as shipped | 0 | 2 | passed, 0 UVM_ERROR |
| shift edge | 0 | 2 | failed, first mismatch 0xa9 read, 0x53 expected |
| shift edge | 3 | 2 | failed, first mismatch 0xa9 read, 0x53 expected |
| shift edge | 0 | 4 | passed, 0 UVM_ERROR |

## Reproduce

Copy the tree fetched by `make vendor-tb`, change the condition at `spi_driver.py:32` to
`self.cpol_val != self.cpha_val`, and run MISO_stress_test with CFG = 0 and PR = 2.

## Impact

Kill table: the vendor testbench is likely to miss mutants that move the MISO sampling point, and
its passes at PR = 2 say nothing about the RX path with a real slave.

## Resolution

Nothing changes in the vendor testbench. This repository's SPI agent drives MISO on the shift edge.

## Cross-references

BUG-05, BUG-10; VPLAN SPI-02; docs/VENDOR_TB_REVIEW.md (Stimulus).

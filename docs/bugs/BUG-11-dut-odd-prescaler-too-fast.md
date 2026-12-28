# BUG-11: odd prescaler values run SCK faster than the specification says

| Field | Value |
|---|---|
| ID | BUG-11 |
| Date found | 2026-12-25 as SI-03, logged as a bug on 2026-12-28 |
| Class | DUT bug |
| Status | confirmed (simulation and code path) |
| Severity | medium: SCK is up to 1.5 times too fast, with no error shown |
| Where | `dut/EF_SPI/hdl/rtl/spi_master.v:76` |
| Found by | code review, then `make repro CASE=pr_odd` |
| Upstream issue | none |

## Summary

The prescaler counts to `PR >> 1` for each half of the SCK period, so the lowest bit of PR has no
effect. An odd PR gives the SCK period of the even value below it.

## Expected

README.md at 33584f0, line 63, PR: `should have a value >= 2. SPI Clock Frequency = System Clock / PR`.
The text does not limit PR to even values. PR = 3 has to give an SCK period of 3 system clocks.

## Actual

| PR | Expected period | Measured period |
|---|---|---|
| 3 | 3 | 2 |
| 5 | 5 | 4 |
| 7 | 7 | 6 |
| 9 | 9 | 8 |

Even values from 2 to 8 are correct.

## Evidence

```verilog
// spi_master.v:76
   wire pulse = (next_clk_count == (clk_divider >> 1)) & enable;
```

## Reproduce

```bash
make repro CASE=pr_odd
```

## Impact

- Firmware that picks an odd PR to stay below the maximum clock of a slave exceeds that limit.
- PR = 3 behaves like PR = 2, so it also shows BUG-05.
- The vendor monitor rounds PR down as well (`spi_monitor.py:101-103`) and cannot report this.

## Resolution

Nothing changes in `dut/`. The reference model expects the period the design gives (`sck_period` in
`tb/refmodel/efspi_ref_model.sv`), so the regression does not fail on this bug, and **the SCK check cannot find
it either**. Only `make repro` compares with the specified value. Worth filing upstream: either the RTL or the
sentence in the README has to change.

## Cross-references

VPLAN REG-03; SPEC_ISSUES SI-03; BUG-05.

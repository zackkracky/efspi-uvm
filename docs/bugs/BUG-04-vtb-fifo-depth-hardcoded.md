# BUG-04: vendor reference model hardcodes the FIFO depth instead of deriving it from FAW

| Field | Value |
|---|---|
| ID | BUG-04 |
| Date found | 2026-12-05 |
| Class | TB bug (vendor) |
| Status | latent (correct at the pinned parameters) |
| Severity | low: no effect at FAW = 4; wrong for any other FAW |
| Where | `verify/uvm-python/spi_ref_model/spi_ref_model.py:36-37` at EF_SPI 33584f0 |
| Found by | code review while locating the `fifo is full` warning emitters |
| Upstream issue | none |

## Summary

Both FIFO models are sized with a literal 16. The DUT sizes its FIFOs from the parameter FAW, so
the model is only correct while FAW stays at its default of 4.

## Expected

README.md at 33584f0, line 251: `|FAW|Log2 of the FIFO depth.|4|`, so the depth is 2^FAW.
EF_SPI_APB.v declares `FAW = 4` (line 27) and sizes the level and threshold signals from it
(lines 91-101).

## Actual

```python
# spi_ref_model.py:36-37 (EF_SPI 33584f0)
        self.fifo_tx = TX_QUEUE(maxsize=16)
        self.fifo_rx = Queue(maxsize=16)
```

## Evidence

- Code above; 16 = 2^4 matches the pinned default, so every run here is unaffected.
- The `fifo is full` warnings (spi_ref_model.py:78 and :127) are where a depth mismatch would first
  show: with a deeper DUT FIFO the model would drop bytes the DUT keeps.

## Reproduce

Not reproducible at the pinned parameters. It would show with the vendor testbench compiled
against a non-default FAW, for example FAW = 3: the model would accept 16 bytes where the DUT
accepts 8.

## Impact

None on this project, which uses the default parameters (VPLAN header: CDW = 8, FAW = 4). Recorded
so that a parameter sweep, if one is ever added, does not inherit a wrong model.

## Resolution

Nothing changes in the vendor testbench. Requirement for this repository's reference model (not
yet written): take FIFO depth from the configuration object, derived from FAW, never from a
literal.

## Cross-references

BUG-02, BUG-03 (same FIFO model); VPLAN FIFO-01.

# BUG-03: vendor reference model substitutes an X pattern when its RX FIFO is empty

| Field | Value |
|---|---|
| ID | BUG-03 |
| Date found | 2026-12-05 |
| Class | TB bug (vendor) |
| Status | latent (code path; never triggered in the ten runs) |
| Severity | low: no effect on the shipped tests; a misleading verdict if it ever fires |
| Where | `verify/uvm-python/spi_ref_model/spi_ref_model.py:102-107` at EF_SPI 33584f0 |
| Found by | code review while locating the warning emitters |
| Upstream issue | none |

## Summary

When the bus reads RXDATA and the model's RX FIFO is empty, the reference model logs a warning and
forwards a fixed string, `"xxxxxxxxxxxxxxxxxxxxxxxx00000000"`, to the scoreboard as its
prediction. A read from an empty FIFO is a stimulus condition the model should either predict from
the spec or report as an error; it is neither.

## Expected

Unverified: the spec's wording on reading RXDATA with the RX FIFO empty. Check EF_SPI.pdf, the
YAML description of RXDATA and the README register table (line 59: `RX Data register; the
interface to the Receive FIFO.`) at 33584f0. If none of them defines the value, that gap belongs
in docs/SPEC_ISSUES.md, not in a substituted pattern.

## Actual

```python
# spi_ref_model.py:102-107 (EF_SPI 33584f0)
            elif td.addr == self.regs.reg_name_to_address["RXDATA"]:
                try:
                    td.data = self.fifo_rx.get_nowait()
                except QueueEmpty:
                    uvm_warning(self.tag, f"reading from rx while fifo is empty")
                    td.data = "xxxxxxxxxxxxxxxxxxxxxxxx00000000"
```

## Evidence

- Code above. Whether the result is a pass or a mismatch depends on how `bus_item.do_compare`
  treats a string against the monitored value. Unverified: read `do_compare` in EF_UVM
  `bus_env/bus_item.py` at 2d5b1e3 before relying on either outcome.
- Not triggered: `grep -c 'reading from rx while fifo is empty'` returns 0 in all ten logs
  (five tests, both clock configurations, seed 1).

## Reproduce

Not triggered by any shipped test. The run that would trigger it: a sequence that reads RXDATA
with no byte received since reset or since the last read.

## Impact

None on current results. If it fires, the verdict for that read is decided by the comparison
detail above rather than by the spec, so an RX underflow mutant could pass or fail for the wrong
reason.

## Resolution

Nothing changes in the vendor testbench. Requirement for this repository's reference model (not
yet written): an RXDATA read on an empty model FIFO is predicted from the spec if the spec defines
it, and otherwise raises an error that names the spec gap.

## Cross-references

BUG-02 (same FIFO model); VPLAN SPI-02, FIFO-01.

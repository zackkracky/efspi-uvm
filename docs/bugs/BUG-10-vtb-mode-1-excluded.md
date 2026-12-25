# BUG-10: vendor configuration never selects SPI mode 1, the mode that exposes BUG-06

| Field | Value |
|---|---|
| ID | BUG-10 |
| Date found | 2026-12-25 |
| Class | TB bug (vendor) |
| Status | confirmed (simulation and code path) |
| Severity | medium: one of four modes is untested and nothing reports it |
| Where | `verify/uvm-python/spi_seq_lib/configure_spi_seq.py:27-28` at EF_SPI 33584f0 |
| Found by | code review |
| Upstream issue | none |

## Summary

The configuration sequence picks CFG from three of the four modes. The line with all four values is
still there, commented out. CPOL = 0, CPHA = 1 is never run, and it fails when it is put back.

## Expected

README.md at 33584f0 documents cpol and cpha as independent bits, so all four modes are supported.

## Actual

```python
# configure_spi_seq.py:27-28
            # data_condition=lambda data: data in [0b00, 0b01, 0b10, 0b11],
            data_condition=lambda data: data in [0b00, 0b01, 0b11],
```

## Evidence

- MISO_stress_test, seed 1, `-DCLKG_GENERIC`, CFG forced to 0b10 on a scratch copy: stops at 3
  UVM_ERROR at PR = 2 and at PR = 4. With 300 idle bus cycles between enable and SS, PR = 4 passes
  with 0 UVM_ERROR, so BUG-06 is the cause there. PR = 2 still fails, from BUG-05.
- Every run recorded so far used one mode: all 11 logs under `vendor_tb/work/sim`, five tests at
  seed 1, print `CPOL = 0 CPHA = 0`.
- Unverified: why upstream removed the value. The repository history was not checked.

## Reproduce

Copy the tree fetched by `make vendor-tb`, change the condition at `configure_spi_seq.py:28` to
`data == 0b10`, and run MISO_stress_test.

## Impact

Kill table: at seed 1 the vendor testbench exercises mode 0 only, so a mutant in another mode
survives for lack of stimulus. A fair comparison runs it over enough seeds to reach its three modes
and states that mode 1 is out of its reach.

## Resolution

Nothing changes in the vendor testbench. This repository covers all four modes and records the
vendor seeds and modes next to every kill rate.

## Cross-references

BUG-06, BUG-09; VPLAN SPI-01, SPI-02; docs/VENDOR_TB_REVIEW.md (Stimulus, Gaps).

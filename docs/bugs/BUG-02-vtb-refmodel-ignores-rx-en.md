# BUG-02: vendor reference model stores received bytes even with rx_en clear

| Field | Value |
|---|---|
| ID | BUG-02 |
| Date found | 2026-12-05 |
| Class | TB bug (vendor) |
| Status | confirmed (simulation and code path) |
| Severity | medium: the model's RX FIFO diverges from the DUT whenever rx_en is 0; masked in the shipped tests |
| Where | `verify/uvm-python/spi_ref_model/spi_ref_model.py:122-127` at EF_SPI 33584f0 |
| Found by | log triage: 484 `writing to rx while fifo is full` warnings in spi_rx_dis_test |
| Upstream issue | none |

## Summary

The vendor reference model pushes every received MISO byte into its RX FIFO model without looking
at CTRL.rx_en. With rx_en clear the DUT stores nothing, while the model fills to 16 entries and
then warns on each further byte. The shipped test that clears rx_en never reads RXDATA, so the
divergence is never compared.

## Expected

README.md at 33584f0, line 106: CTRL bit 2, `rx_en`, `enable storing bytes recieved from slave`.
With rx_en = 0 no received byte enters the RX FIFO, so a model of that FIFO stays empty and
STATUS.RX_E (bit 2, line 122) stays 1.

## Actual

```python
# spi_ref_model.py:121-127 (EF_SPI 33584f0)
        # check data sent while the csb isn't asserted
        if self.regs.read_reg_value(self.regs.reg_name_to_address["CTRL"]) & 0b1 == 0b0:
            uvm_error(self.tag, "Data sent while csb is not asserted")
        try:
            self.fifo_rx.put_nowait(tr.MISO)
        except QueueFull:
            uvm_warning(...)  # "writing to rx while fifo is full so ignore the value ..."
```

The only CTRL bit the model reads is bit 0 (SS); a search of the file for `rx_en` or `RX_EN`
finds nothing.

## Evidence

- `spi_rx_dis_seq.py:35-37` writes CTRL with `data == 0b011`: SS = 1, enable = 1, rx_en = 0.
  The sequence then runs `num_iterations` transfers, default 500 (`:20`), and finally asserts
  STATUS.RX_E = 1 (`:49-59`).
- Runs, seed 1, EF_SPI 33584f0 / EF_IP_UTIL a2b3fb6 / EF_UVM 2d5b1e3, Icarus Verilog 12.0,
  Python 3.14.4, cocotb 1.9.2, uvm-python 0.4.0: spi_rx_dis_test passes in both clock
  configurations with 0 UVM_ERROR, and logs 484 warnings from `spi_ref_model.py(127)` in each.
- 500 transfers into a 16-entry model FIFO (`fifo_rx = Queue(maxsize=16)`, `:37`) leave
  500 - 16 = 484 rejected bytes, exactly the warning count. The DUT's FIFO is empty at the end of
  the same run, because the sequence's RX_E assertion did not fire.
- The model's FIFO content is what the scoreboard sees on an RXDATA read (`:102-104`), so the
  divergence would be compared if the test read RXDATA.

## Reproduce

```bash
make vendor-tb TEST=spi_rx_dis_test SEED=1
grep -c 'writing to rx while fifo is full' vendor_tb/work/sim/spi_rx_dis_test-seed1-*/test.log
```

Expect 484 per log. `VTB_MACROS=` gives the as-shipped clock configuration; same count.

## Impact

- In the shipped tests the divergence is harmless: rx_en is only cleared in spi_rx_dis_test, which
  never reads RXDATA.
- A test that clears rx_en and later reads RXDATA would compare the DUT against stale model bytes,
  giving a false mismatch, or hide a real one if the DUT wrongly stores the same bytes.
- Kill table: a mutant that ignores rx_en can be killed by the vendor testbench only through the
  single RX_E assertion in spi_rx_dis_seq, not through its scoreboard.

## Resolution

Nothing changes in the vendor testbench. Requirement for this repository's testbench (not yet
written): the reference model gates RX FIFO writes on CTRL.rx_en from the spec (VPLAN SPI-02),
and a directed case toggles rx_en with RXDATA reads on both sides of the change.

## Cross-references

VPLAN SPI-02, FIFO-01; BUG-01 (same component); docs/VENDOR_TB_REVIEW.md (Checking).

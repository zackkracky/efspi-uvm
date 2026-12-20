# BUG-01: vendor reference model passes STATUS and RIS reads through unchecked

| Field | Value |
|---|---|
| ID | BUG-01 |
| Date found | 2026-12-05 |
| Class | TB bug (vendor) |
| Status | confirmed (code path) |
| Severity | high: status and raw-interrupt register values cannot fail the vendor scoreboard |
| Where | `verify/uvm-python/spi_ref_model/spi_ref_model.py:96-101` at EF_SPI 33584f0 |
| Found by | log triage of the vendor-testbench warnings, then reading the reference model's read path |
| Upstream issue | none |

## Summary

On a bus read of STATUS or RIS, the vendor reference model forwards the monitored transaction to
the scoreboard with its data untouched. The scoreboard then compares the DUT's read value with a
copy of itself, so those two registers match by construction whatever the DUT returns.

## Expected

The reference model predicts the value of every register it forwards. README.md at 33584f0
defines both: STATUS (`|STATUS|0014|0x00000000|r|`, line 64) with bits TX_E, TX_F, RX_E, RX_F,
TX_B, RX_A, busy and done (lines 120-127), and RIS (`Raw Interrupt Status; reflects the current
interrupts status`, line 72).

## Actual

The read branch clones the monitored item and leaves its data alone for these two addresses:

```python
# spi_ref_model.py:91-101, 110 (EF_SPI 33584f0)
        elif td.kind == bus_item.READ:
            ...
            data = self.regs.read_reg_value(td.addr)
            td = td.clone()
            if td.addr in [
                self.regs.reg_name_to_address["ris"],
                self.regs.reg_name_to_address["STATUS"],
            ]:
                # pass value as it is until logic of ris is implemented
                pass
            ...
            self.bus_bus_export.write(td)  # this is output to the scoreboard
```

Every other read address takes `td.data = data`, the model's own value (lines 108-109).

## Evidence

- The monitor feeds both sides: `bus_env.bus_bus_export` connects to `scoreboard.analysis_imp_bus`
  and to `ref_model._ap_bus` (two of the 19 `Connection Warning` lines in every vendor run).
- `EF_UVM/scoreboard.py:63-78` (EF_UVM 2d5b1e3) takes one item from each queue and reports
  `Bus mismatch` only when `val.do_compare(exp)` fails. For STATUS and RIS, `exp` is a clone of
  `val`.
- MIS is not affected: it falls into the `else` branch and is compared against the model's value.
- Unverified: whether a later upstream commit implements these two registers. Check
  `spi_ref_model.py` on the current default branch of efabless/EF_SPI and of the fossi-foundation
  copy before filing anything.

## Reproduce

Not yet shown in simulation; the code path above is the evidence. The run that would show it: any
frozen mutant that corrupts a STATUS flag or a RIS bit, run through `make vendor-tb`, survives the
vendor scoreboard unless a sequence reads STATUS and asserts on it itself.

## Impact

- Mutants confined to STATUS flags or RIS bits can only be killed by the vendor testbench outside
  the scoreboard. Found so far: one sequence assertion, `spi_rx_dis_seq.py:49-59` (RX_E after
  transfers with rx_en clear), and the STATUS polling loops in `spi_base_seq.py:20-58`
  (`wait_tx_fifo_empty`, `wait_rx_fifo_not_empty`), which can turn a stuck flag into a hang rather
  than a reported mismatch. Unverified: whether a hang ends in a timeout that fails the test.
- Kill-table expectation, to be tested rather than assumed: STATUS and interrupt mutant classes are
  where this repository's scoreboard should kill what the vendor's misses.
- The irq line has its own comparison (`scoreboard.py`, the `q_irq` queues). That path was not
  analysed here; this entry covers register reads only.

## Resolution

Nothing changes in the vendor testbench. Requirement for this repository's reference model (not
yet written): predict STATUS and RIS from the spec (VPLAN FIFO-01, FIFO-02, IRQ-01) and never
forward an observed value as its own prediction. Whether to file upstream is decided after the
upstream check above.

## Cross-references

VPLAN FIFO-01, FIFO-02, IRQ-01, IRQ-02; docs/VENDOR_TB_REVIEW.md (Checking); BUG-02.

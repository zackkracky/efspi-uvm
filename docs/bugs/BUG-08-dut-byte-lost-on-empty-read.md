# BUG-08: reading RXDATA from an empty FIFO in the clock a byte arrives loses that byte

| Field | Value |
|---|---|
| ID | BUG-08 |
| Date found | 2026-12-25 |
| Class | DUT bug |
| Status | confirmed (simulation and code path) |
| Severity | low: needs a read of an empty FIFO in one exact clock |
| Where | `dut/EF_IP_UTIL/hdl/ef_util_lib.v:258-261` |
| Found by | code review, then `make repro CASE=rx_collision` |
| Upstream issue | none |

## Summary

When a FIFO is written and read in the same clock, both pointers advance and the empty flag is left
alone. If the FIFO was empty, the new byte is skipped: it is not returned by the read and it is not
in the FIFO afterwards.

## Expected

The spec does not say what a read of an empty RX FIFO returns. It does say RXDATA is `the interface
to the Receive FIFO` (README.md at 33584f0), so a byte received with rx_en = 1 and room in the FIFO
must be readable once.

## Actual

One byte is received while RXDATA is read once, k clocks after the TXDATA write, for k = 0 to 79.
At k = 32 the read returns old FIFO memory and RX_FIFO_LEVEL is 0 afterwards. At every other offset
the byte is either returned or still queued.

## Evidence

```verilog
// ef_util_lib.v:258-261
            2'b11: begin
                w_ptr_next = w_ptr_succ;
                r_ptr_next = r_ptr_succ;
            end
```

The read-only and write-only branches above it both update the empty flag and the level. This one
updates neither, which is right for a FIFO that already holds data and wrong for an empty one.
`rx_collision` gives the same result on Icarus Verilog 12.0 and Verilator 5.054, with and without
`CLKG_GENERIC`.

## Reproduce

```bash
make repro CASE=rx_collision
```

## Impact

Firmware that checks RX_E before every read never hits it. Firmware that reads RXDATA blindly can
lose a byte with no flag set. VPLAN SPI-02 and FIFO-01.

## Resolution

Nothing changes in `dut/`. Random traffic checks RX_E before reading, so the scoreboard stays exact;
`bug08_test` sweeps the read over 31 offsets and passes only while a byte is lost. It loses one or two:
the prescaler runs freely, so the arrival moves by a clock from byte to byte.

## Cross-references

VPLAN SPI-02, FIFO-01; BUG-03 (vendor model on an empty read).

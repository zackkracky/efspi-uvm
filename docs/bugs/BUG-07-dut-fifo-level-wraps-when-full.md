# BUG-07: FIFO level reads 0 when the FIFO is full, which inverts TX_B and RX_A

| Field | Value |
|---|---|
| ID | BUG-07 |
| Date found | 2026-12-25 |
| Class | DUT bug |
| Status | confirmed (simulation and code path) |
| Severity | medium: wrong level and threshold flags at exactly 16 entries |
| Where | `dut/EF_IP_UTIL/hdl/ef_util_lib.v:183`, used at `dut/EF_SPI/hdl/rtl/EF_SPI.v:83-84` |
| Found by | code review, then `make repro CASE="tx_full rx_full"` |
| Upstream issue | none |

## Summary

The FIFO holds 16 entries but its level counter has 4 bits, so 16 reads back as 0. The threshold
flags are computed from that counter: a full TX FIFO reports "below threshold" and a full RX FIFO
stops reporting "above threshold".

## Expected

README.md at 33584f0, STATUS: bit 4 `Transmit FIFO level is Below Threshold`, bit 5 `Receive FIFO
level is Above Threshold`. With 16 entries and a threshold of 8, TX_B = 0 and RX_A = 1.

## Actual

Threshold 8 in both cases:

| FIFO | Entries | Level register | Flag |
|---|---|---|---|
| TX | 15 | 15 | TX_B = 0, correct |
| TX | 16 (TX_F = 1) | 0 | TX_B = 1, wrong |
| RX | 15 | 15 | RX_A = 1, correct |
| RX | 16 (RX_F = 1) | 0 | RX_A = 0, wrong |

## Evidence

```verilog
// ef_util_lib.v:183
    reg [AW-1:0] level_reg;
// EF_SPI.v:83-84
    assign      tx_level_below = tx_level < tx_threshold;
    assign      rx_level_above = rx_level > rx_threshold;
```

`tx_full` and `rx_full` give 2 mismatches each, identical on Icarus Verilog 12.0 and Verilator
5.054, with and without `CLKG_GENERIC`.

## Reproduce

```bash
make repro CASE="tx_full rx_full"
```

## Impact

- Firmware that polls RX_A to drain the FIFO sees nothing to do just as the FIFO fills up.
- A full TX FIFO raises the TXB interrupt, which asks for more data.
- RIS.RXA is sticky (SPEC_ISSUES SI-04), so an RXA seen earlier survives until it is cleared.

VPLAN FIFO-01 and FIFO-02.

## Resolution

Nothing changes in `dut/`. The spec gives the level field 4 bits, so reading 0 at 16 entries is a
spec limit (SPEC_ISSUES SI-05); the flags are the bug. The reference model compares the true
occupancy with the threshold. Worth filing upstream against EF_IP_UTIL and EF_SPI.

## Cross-references

VPLAN FIFO-01, FIFO-02, IRQ-01; SPEC_ISSUES SI-05; BUG-04 (vendor model FIFO depth).

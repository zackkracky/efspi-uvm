# Spec issues

Ambiguities or contradictions between EF_SPI.pdf, EF_SPI.yaml and README.md at the pinned commit (33584f0).
Each entry: what the spec says (with location), why it is ambiguous, what the RTL does (observed through the bus, not read off internals for the model), resolution used by the reference model, upstream issue link if filed.

Status: `candidate` (not yet checked), `confirmed`, `not an issue`.
README line numbers refer to README.md at 33584f0. The PDF repeats the README tables with the same values. Observations come from `make repro`, case `regs` unless another case is named.

| ID | Subject | Status |
|---|---|---|
| SI-01 | Mode column says `w` for readable registers | confirmed |
| SI-02 | STATUS and RIS reset values | confirmed |
| SI-03 | Odd PR values | confirmed |
| SI-04 | Interrupt flags are sticky | confirmed |
| SI-05 | FIFO level cannot show a full FIFO | confirmed |
| SI-06 | Reads of write-only registers | confirmed |
| SI-07 | Transfers with SS released | confirmed |
| SI-08 | GCLK and enable missing from the start-up steps | confirmed |

## SI-01 Register table mode column
- Status: confirmed
- Spec: the README register table gives mode `w` for CFG, CTRL, PR, IM, MIS, RIS, IC, GCLK, FIFO THRESHOLD and FLUSH; `r` for RXDATA, STATUS and FIFO LEVEL.
- Ambiguity: `w` cannot mean write-only. The MIS row (line 73) has mode `w` and says "On a read, this register gives the current masked status" and "A write has no effect".
- RTL behaviour: CFG reads back the value written. Writing 0x3f to RIS changes nothing.
- Model resolution: access is set per register in scripts/yaml2rdl.py. RW: CFG, CTRL, PR, IM, GCLK, both THRESHOLD. RO: RXDATA, STATUS, both LEVEL, MIS, RIS. WO: TXDATA, IC, both FLUSH.
- Upstream issue: none

## SI-02 STATUS and RIS reset values
- Status: confirmed
- Spec: both rows give reset value 0x00000000 (lines 64 and 72). STATUS bits 0 and 2 mean "Transmit FIFO is Empty" and "Receive FIFO is Empty".
- Ambiguity: both FIFOs are empty after reset, so the bit descriptions require 0x05 and the table says 0x00.
- RTL behaviour: both read 0x05 after reset.
- Model resolution: the bit descriptions win. The generated RAL keeps the table value, so the reset test leaves STATUS and RIS out of the generic sequence and checks them for 0x05 directly.
- Upstream issue: none

## SI-03 Odd PR values
- Status: confirmed
- Spec: "SPI Clock Frequency = System Clock / PR" for PR >= 2 (line 63). No restriction to even values.
- Ambiguity: none in the text; the RTL does not follow it.
- RTL behaviour: PR = 3, 5, 7, 9 give SCK periods of 2, 4, 6, 8 system clocks (`make repro CASE=pr_odd`).
- Model resolution: SCK period = PR for even values. For odd values the monitor expects PR - 1 and this entry is the waiver.
- Upstream issue: none

## SI-04 Interrupt flags are sticky
- Status: confirmed
- Spec: RIS "reflects the current interrupts status" (line 72). IC clears a flag on a write of 1 (line 74).
- Ambiguity: "current" suggests RIS follows the condition, but a clear register only makes sense for a latched flag. Nothing says what a clear does while the condition still holds.
- RTL behaviour: RIS.TXE stays 1 after a byte is queued, until IC is written. Clearing it while the TX FIFO is empty sets it again at once.
- Model resolution: a flag sets while its condition holds and stays set until IC clears it; with the condition still true it sets again.
- Upstream issue: none

## SI-05 FIFO level cannot show a full FIFO
- Status: confirmed
- Spec: the level field is 4 bits (lines 136 and 163) and the FIFO depth is 2^FAW = 16 (FAW: "Log2 of the FIFO depth", EF_SPI.yaml).
- Ambiguity: 16 does not fit in 4 bits. The spec does not say what the register reads when the FIFO is full.
- RTL behaviour: 0 (`make repro CASE="tx_full rx_full"`).
- Model resolution: level register = occupancy modulo 16. The threshold flags use the true occupancy; the RTL does not, see BUG-07.
- Upstream issue: none

## SI-06 Reads of write-only registers
- Status: confirmed
- Spec: TXDATA and IC have mode `w` and reset value 0x00000000.
- Ambiguity: a reset value for a register that cannot be read has no visible meaning.
- RTL behaviour: both read 0xdeadbeef, the value the wrapper returns for any address it does not decode.
- Model resolution: read data of WO registers is not compared.
- Upstream issue: none

## SI-07 Transfers with SS released
- Status: confirmed
- Spec: CTRL.SS is "Slave Select (Active High)" and CTRL.enable is "enable spi master pulse generation" (CTRL register table).
- Ambiguity: nothing says whether a queued byte waits for SS.
- RTL behaviour: with enable = 1 and SS = 0 the byte leaves the TX FIFO and is shifted out with csb high, so no slave receives it (`make repro CASE=unspecified`).
- Model resolution: such a byte is consumed and not expected at the slave. Random traffic keeps SS = 1 while data is queued.
- Upstream issue: none

## SI-08 GCLK and enable missing from the start-up steps
- Status: confirmed
- Spec: `firmware_guidelines` in EF_SPI.yaml (lines 38-41) lists PR, CFG and SS. GCLK resets to 0, "disable clock".
- Ambiguity: with clock gating built in, following the three steps never starts a transfer. GCLK and CTRL.enable are both missing.
- RTL behaviour: with `CLKG_GENERIC`, a TXDATA write while GCLK = 0 is lost and nothing reports it (`make repro CASE=unspecified`). Without the define GCLK has no effect and the byte is accepted.
- Model resolution: the configure sequence writes GCLK = 1 first. A TXDATA write with GCLK = 0 is not predicted.
- Upstream issue: none

## Entry template
## SI-NN Title
- Status:
- Spec:
- Ambiguity:
- RTL behaviour:
- Model resolution:
- Upstream issue:

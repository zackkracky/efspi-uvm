# Verification plan: EF_SPI_APB

DUT: efabless EF_SPI at commit 33584f0 (see dut/UPSTREAM.md), APB wrapper EF_SPI_APB, parameters CDW=8, FAW=4.
Spec sources (only these): EF_SPI.pdf, EF_SPI.yaml (v1.1.0), README.md at the pinned commit. "README" below means that copy.

Status per row: `open` (with reason), `covered` (by the coverage item named), or `waived` (with reason).
Coverage percentages are not typed here; they are generated into results/ by `make cov`.

## Register names

| Offset | Spec name (README/YAML) | Alias | Where the alias is used |
|---|---|---|---|
| 0xFF10 | GCLK | CLKGATE | EF_UVM bus_env/bus_regs.py (vendor TB) |

## Clock configuration

GCLK only gates when the RTL is compiled with `CLKG_GENERIC`: `ef_util_lib.v:389` then drives
`clk_o = clk & clk_en`, while `:391` ties `clk_o` to `clk` and the register has no effect. Nothing
under the DUT or the vendor testbench defines it, so the define has to come from the compile line.

Decided 2026-12-05: both testbenches run gated. The five upstream tests pass in both configurations
at seed 1, with 0 UVM_ERROR and 0 UVM_FATAL either way, so running gated costs no vendor-side
coverage and keeps REG-04 reachable; clock-gating mutants stay in the frozen set. The Makefile
carries the config (`DUT_DEFINES` for Verilator, `VTB_MACROS` for the vendor flow) and
docs/VENDOR_TB_REVIEW.md records the per-test numbers.

## Rows

| ID | Feature | Spec ref | Stimulus | Check | Coverage item | Status |
|---|---|---|---|---|---|---|
| REG-01 | Reset values of all registers | README register table; YAML | uvm_reg_hw_reset_seq; STATUS and RIS read directly (SI-02) | RAL mirror compare; STATUS = RIS = 0x05 | reg field reset sampled | open: M1 |
| REG-02 | Access policy of every field | README register table; YAML | uvm_reg_bit_bash_seq | RAL mirror compare | reg field access | open: M1 |
| REG-03 | PR prescaler, SCK = clk / PR, PR >= 2 | README PR row | write PR, run traffic; PR = 2 and 3 directed (BUG-05) | SPI monitor measures SCK period, odd PR per SI-03 | PR values | open: M2 |
| REG-04 | GCLK enables the core clock | README GCLK row | write GCLK 0/1 | traffic stalls with GCLK=0 | GCLK values | open: M3 |
| SPI-01 | TX path: TXDATA write to MOSI byte, 4 CPOL/CPHA modes | README CFG, PDF | virtual seq: configure via RAL, write TXDATA; first transfer without SCK settling directed (BUG-06) | scoreboard: predicted vs observed MOSI | mode x data pattern | open: M2 |
| SPI-02 | RX path: MISO byte to RXDATA, 4 modes, rx_en | README CTRL, PDF | reactive SPI slave drives MISO on the shift edge; empty-read collision directed (BUG-08) | scoreboard: predicted vs read RXDATA | mode x data pattern | open: M2 |
| SPI-03 | SS and enable control | README CTRL | toggle SS, enable | SPI monitor, scoreboard | CTRL fields | open: M2 |
| FIFO-01 | TX/RX FIFO level, empty and full flags | README FIFO regs, STATUS | fill and drain FIFOs | reference model level vs register/flags, full FIFO per SI-05 (BUG-07) | mode x FIFO level (empty, threshold, full) | open: M2/M3 |
| FIFO-02 | FIFO threshold flags TXB, RXA | README THRESHOLD regs | sweep threshold | reference model vs STATUS/RIS | threshold values | open: M3 |
| FIFO-03 | FIFO flush | README FLUSH regs | flush with data queued | level = 0, flags | flush hit | open: M3 |
| IRQ-01 | Interrupt flags set (RIS), masked (MIS, IM), irq line | README interrupt flags table | traffic + IM sweep | reference model vs RIS/MIS/irq, sticky flags per SI-04 | flag x set | open: M3 |
| IRQ-02 | Interrupt clear via IC | README IC row | write IC per flag | flag cleared in RIS/MIS | flag x clear | open: M3 |

## Out of scope until after 3 Apr 2027

Error-injection callbacks; clock-divider x mode crosses; SS-toggling coverage; extra factory-override test variants; gate-level runs.

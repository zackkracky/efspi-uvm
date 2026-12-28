# EF_SPI UVM verification report

The tables in sections 1, 4 and 6 are written by `make report` from the JSON files in results/. No number in them is typed by hand.

## 1. Result

<!-- results:summary -->
| Result | Value |
| --- | --- |
| Regression | 40 of 40 runs passed, 11 tests |
| Functional coverage | 100.0 % (196 of 196 bins) |
| Verification plan rows | 1 waived, 11 covered |
| Code coverage | line 100.0 %, branch 98.9 %, toggle 95.3 % |
| Mutants killed, this testbench | 16 of 17 |
| Mutants killed, vendor testbench | 7 of 17 |
<!-- /results -->

The design has bugs, which were found by reading the specification against the RTL and then confirmed in simulation. [BUG_LOG](BUG_LOG.md) lists them. Each has a reproduction that runs on Icarus Verilog without UVM (`make repro`). The vendor testbench passes even though BUG-05 and BUG-06 are present, and BUG-09 and BUG-10 explain why.

A passing regression does not mean that the design is free of bugs. The tests named `bugNN_test` expect the errors of one documented bug, and they fail if those errors stop appearing.

![BUG-05: datao takes the old value of MISO](img/bug05-miso-one-bit-late.png)

BUG-05 is the most serious one, because PR = 2 is the reset value: `spi_master.v` samples MISO through one register too many when SCK runs at half the system clock.

## 2. Design under test

[EF_SPI](https://github.com/efabless/EF_SPI) is an SPI controller from efabless. It is vendored unmodified at a pinned commit ([UPSTREAM](../dut/UPSTREAM.md)) and verified through its APB wrapper, `EF_SPI_APB`. It sends and receives 8-bit frames, most significant bit first, in all four CPOL/CPHA modes. It has a transmit and a receive FIFO of 16 bytes each, a clock prescaler, and six interrupt flags on one interrupt line.

The design is compiled with `CLKG_GENERIC`, so the GCLK register really gates the core clock. Both testbenches run in this configuration.

## 3. Testbench and method

```mermaid
flowchart LR
  seq[Virtual sequences] --> ral[Register model]
  ral --> apb[APB agent]
  apb <--> dut[EF_SPI_APB]
  dut <--> spi[SPI agent, reactive slave]
  apb --> sb[Scoreboard and reference model]
  spi --> sb
  apb --> pred[Predictor] --> ral
  sb --> cov[Coverage]
```

- The register model is generated from `EF_SPI.yaml` with PeakRDL. A predictor updates it from the APB monitor.
- The SPI agent acts as the slave. It changes MISO on the shift edge, as a real slave does. The vendor driver changes it on the sampling edge, which hides BUG-05.
- The reference model is written from the datasheet, the register description and the decisions in [SPEC_ISSUES](SPEC_ISSUES.md). It uses no signal from inside the design.
- Two timing allowances were sized from the design: how long a byte may take to enter or leave a FIFO, and how long a flag may take to show. The specification gives no latency for either.
- Neither bus shows the exact clock in which a byte enters or leaves a FIFO. The model therefore keeps a range of possible FIFO levels while a byte moves, and the scoreboard accepts any value in that range.

To measure what the checks can catch, single faults (mutants) are put into copies of the design. The set was frozen and its hashes were committed before either testbench ran on it. A testbench kills a mutant when at least one of its runs fails. No check was changed after the freeze, so a mutant that survives is reported as a survivor.

## 4. Measurements

### Regression

<!-- results:regression -->
| Test | Runs | Passed | Failing seeds | Checks that fired | Seconds |
| --- | --- | --- | --- | --- | --- |
| `hello_test` | 1 | 1 | - | - | 0.0 |
| `reg_reset_test` | 1 | 1 | - | - | 0.2 |
| `reg_bit_bash_test` | 1 | 1 | - | - | 1.3 |
| `smoke_test` | 2 | 2 | - | - | 1.2 |
| `fifo_test` | 3 | 3 | - | - | 10.8 |
| `irq_test` | 6 | 6 | - | - | 4.2 |
| `ctrl_test` | 3 | 3 | - | - | 14.3 |
| `bug05_test` | 1 | 1 | - | - | 0.9 |
| `bug06_test` | 1 | 1 | - | - | 0.2 |
| `bug08_test` | 1 | 1 | - | - | 0.7 |
| `random_test` | 20 | 20 | - | - | 117.4 |
<!-- /results -->

### Coverage by verification plan row

The rows are defined in [VPLAN](VPLAN.md).

<!-- results:coverage -->
| Plan row | Feature | Bins hit | Coverage | Status |
| --- | --- | --- | --- | --- |
| REG-01 | Reset values of all registers | 0 of 0 | n/a | waived: no bins: reg_reset_test compares every reset value and has to pass |
| REG-02 | Access policy of every field | 24 of 24 | 100.0 % | covered |
| REG-03 | PR prescaler, SCK = clk / PR, PR >= 2 | 6 of 6 | 100.0 % | covered |
| REG-04 | GCLK enables the core clock | 2 of 2 | 100.0 % | covered |
| SPI-01 | TX path: TXDATA write to MOSI byte, 4 CPOL/CPHA modes | 34 of 34 | 100.0 % | covered |
| SPI-02 | RX path: MISO byte to RXDATA, 4 modes, rx_en | 36 of 36 | 100.0 % | covered |
| SPI-03 | SS and enable control | 4 of 4 | 100.0 % | covered |
| FIFO-01 | TX/RX FIFO level, empty and full flags | 54 of 54 | 100.0 % | covered |
| FIFO-02 | FIFO threshold flags TXB, RXA | 16 of 16 | 100.0 % | covered |
| FIFO-03 | FIFO flush | 2 of 2 | 100.0 % | covered |
| IRQ-01 | Interrupt flags set (RIS), masked (MIS, IM), irq line | 26 of 26 | 100.0 % | covered |
| IRQ-02 | Interrupt clear via IC | 6 of 6 | 100.0 % | covered |

| Code coverage (Verilator 5.054 2026-11-01 rev v5.054) | Hit | Coverage |
| --- | --- | --- |
| Line | 84 of 84 | 100.0 % |
| Branch | 95 of 96 | 98.9 % |
| Toggle | 1247 of 1308 | 95.3 % |
<!-- /results -->

Power-up values are 0 in the coverage run, because random ones would count as toggles. The branch and toggle points it misses cannot be reached with legal traffic:

- `ef_util_lib.v:250`, the `else` of `if(~full_reg)`: line 198 already gates the write with `~full_reg`.
- `PADDR` bits 0, 1, 5 to 7 and 16 to 31: no register address uses them.
- `PREADY` is tied to 1. The upper bits of `PRDATA` change only for the fixed `0xDEADBEEF` reply to a write-only address, and the missing ones are its zeros.
- `rst_n` of the clock gate cell: the APB wrapper leaves it unconnected (`EF_SPI_APB.v:67-73`).
- `shift_count[4]` in `spi_master.v`: the counter stops at 15.

### Mutants

<!-- results:killtable -->
| Mutant | Class | This testbench | Checks that fired | Vendor testbench | Checks that fired |
| --- | --- | --- | --- | --- | --- |
| M01 | spi mode | killed (32 of 36 runs) | `SPI_IDLE` | killed (7 of 18 runs) | `scoreboard`, `ip_monitor` |
| M02 | spi edge | killed (34 of 36 runs) | `SPI_HOLD` | survived (0 of 18 runs) | - |
| M03 | bit order | killed (34 of 36 runs) | `SB_RXDATA` | killed (12 of 18 runs) | `scoreboard` |
| M04 | shift count | killed (30 of 36 runs) | `SB_STATUS`, `SB_IRQ`, `SB_MOSI`, `SB_RXDATA`, `SB_BUSY`, `SB_DONE`, `SB_EXTRA`, `SB_LEVEL`, `REF_STIM`, `SB_FLAGS`, `SB_SCK` | killed (6 of 18 runs) | `scoreboard`, `ip_monitor` |
| M05 | prescaler | killed (34 of 36 runs) | `SB_SCK` | killed (18 of 18 runs) | `ip_monitor` |
| M06 | fifo full | killed (3 of 36 runs) | `SB_MOSI`, `SB_RXDATA` | killed (9 of 18 runs) | `scoreboard` |
| M07 | fifo level | killed (14 of 36 runs) | `SB_STATUS`, `SB_LEVEL`, `SB_IRQ`, `REF_STIM` | survived (0 of 18 runs) | - |
| M08 | fifo flush | killed (6 of 36 runs) | `SB_STATUS`, `SB_BUSY`, `SB_IRQ`, `SB_FLAGS`, `STALL` | survived (0 of 18 runs) | - |
| M09 | threshold compare | killed (36 of 36 runs) | `SB_STATUS`, `SB_FLAGS`, `SB_IRQ`, `REGVAL`, `REF_STIM` | survived (0 of 18 runs) | - |
| M10 | interrupt set | killed (25 of 36 runs) | `SB_FLAGS`, `SB_IRQ` | survived (0 of 18 runs) | - |
| M11 | interrupt clear | killed (17 of 36 runs) | `SB_IRQ`, `SB_FLAGS` | survived (0 of 18 runs) | - |
| M12 | interrupt line | killed (14 of 36 runs) | `SB_IRQ` | survived (0 of 18 runs) | - |
| M13 | register decode | killed (20 of 36 runs) | `SB_STATUS`, `SB_BUSY`, `SB_IRQ`, `SB_DONE`, `SB_MOSI`, `SB_SCK`, `TIMEOUT`, `SPI_PARTIAL`, `SB_FLAGS`, `SB_LEVEL`, `REF_STIM`, `STALL`, `SPI_IDLE`, `SB_RXDATA` | survived (0 of 18 runs) | - |
| M14 | reset value | killed (1 of 36 runs) | `RegModel` | killed (12 of 18 runs) | `ip_monitor` |
| M15 | rx enable | killed (18 of 36 runs) | `SB_STATUS`, `SB_IRQ`, `SB_RXDATA`, `SB_FLAGS`, `SB_LEVEL`, `REF_STIM` | killed (3 of 18 runs) | `sequence failed` |
| M16 | chip select | survived (0 of 36 runs) | - | survived (0 of 18 runs) | - |
| M17 | clock gating | killed (3 of 36 runs) | `SB_EXTRA` | survived (0 of 18 runs) | - |

- Killed by both testbenches: M01, M03, M04, M05, M06, M14, M15
- Killed by this testbench only: M02, M07, M08, M09, M10, M11, M12, M13, M17
- Killed by the vendor testbench only: none
- Killed by neither: M16
<!-- /results -->

M16 survives both testbenches, and here that is a gap in the checks of this one. With M16, csb goes high between bytes although CTRL.SS stays 1. The SPI monitor reports csb rising inside a byte, but accepts it between two bytes, and the scoreboard never compares csb with SS. The set was frozen before the run, so the check was not added afterwards.

The kills do not all have the same quality. The vendor testbench kills M15 because a sequence fails, not because it compares received data with rx_en.

The vendor sequences never access the interrupt, threshold and flush registers, and they never select mode 1 ([VENDOR_TB_REVIEW](VENDOR_TB_REVIEW.md)). When a vendor run lets a mutant in one of those areas survive, the cause is missing stimulus. The vendor testbench runs on Icarus Verilog and this one on Verilator, so the report compares kills and does not compare code coverage.

## 5. Limits

- The simulator is Verilator, which has two logic states. An unknown value does not propagate as X. Registers get random power-up values instead, so a missing reset can show up as a wrong value.
- Some constructs are not supported by the pinned tools. [TOOL_GAPS](TOOL_GAPS.md) lists each one with its workaround.
- For odd prescaler values the design divides by one less than the specification says. The SCK check accepts this, and SPEC_ISSUES SI-03 records the waiver.
- A full FIFO makes the design report the wrong level and threshold flags (BUG-07). The scoreboard accepts and counts those reads, so a second fault that looks exactly the same at 16 bytes would be missed.
- Received data is checked in random traffic from PR = 4 upwards, because BUG-05 corrupts it at 2 and 3. `bug05_test` covers those two values.
- The mutants were chosen for this project from the RTL, one per bug class. They are not a random sample, so a kill rate compares two testbenches on this set and does not predict how many real bugs either would find.
- Every mutant was shown to differ from the original in a separate bench, so a survivor is a miss and not an equivalent design.
- Icarus has four logic states and Verilator two. The vendor APB monitor reports an unknown read value as an error, which can kill a mutant that this testbench sees only as a wrong value.
- Only one parameter set was verified: an 8-bit prescaler and 16-entry FIFOs.
- Error injection, crosses of clock divider and mode, and gate-level simulation are out of scope.

### Blind spots found by review

After the kill table was complete, the checks were reviewed for faults they cannot see. Each suspicion was
tried as a fault in a scratch copy of the design. All 40 runs of the suite pass with every one of them. They
are not part of the frozen set and not counted in the kill rate.

| Fault that goes unnoticed | Why |
|---|---|
| IRQ is high only during APB transfers | the line is sampled only when a transfer completes |
| csb goes low while CTRL.SS = 0 | csb is never compared with SS, the same gap as M16 |
| MOSI glitches one clock after the sampling edge | MOSI is compared at the sampling edge only |
| CTRL is also written at 0x2c | no test accesses an address outside the register map |
| IM keeps its value through a reset | reset is applied once, before any traffic |
| RXDATA has further wrong bits at PR = 2 and 3 | `bug05_test` accepts any wrong RXDATA value, not only the late bit of BUG-05 |

The vendor reference model does report a byte sent while CTRL.SS = 0. The faults were not run on the vendor
testbench.

## 6. Commits and tool versions

<!-- results:versions -->
| File | Command | Commit | Date |
| --- | --- | --- | --- |
| results/regress.json | `regress.py --bin build/sim/sim --jobs 12 --json results/regress.json hello_test:1 reg_reset_test:1 reg_bit_bash_test:1 smoke_test:1-2 fifo_test:1-3 irq_test:1-6 ctrl_test:1-3 bug05_test:1 bug06_test:1 bug08_test:1 random_test:1-20` | `10326983ba3a` | 2026-12-25 11:56 UTC |
| results/coverage.json | `coverage.py build/covlogs/*.dat --json results/coverage.json` | `10326983ba3a` | 2026-12-25 11:56 UTC |
| results/killtable.json | `mutate.py --own reg_reset_test:1 reg_bit_bash_test:1 smoke_test:1-2 fifo_test:1-3 irq_test:1-6 ctrl_test:1-3 random_test:1-20 --vendor spi_pr_test:1-6 MOSI_stress_test:1-3 MISO_stress_test:1-3 MISO_MOSI_test:1-3 spi_rx_dis_test:1-3 --jobs 12 --json results/killtable.json` | `10326983ba3a` | 2026-12-27 01:28 UTC |

| Tool | Version |
| --- | --- |
| verilator | Verilator 5.054 2026-11-01 rev v5.054 |
| uvm | verilator/uvm 656f20d (IEEE 1800.2-2020) |
| z3 | Z3 version 5.3.3 - 64 bit - build hashcode 430d19e697e2ec9bad79ff210d41b4a7a5fcfa3e |
| iverilog | Icarus Verilog version 12.0 (stable) () |
| python | 3.14.4 |
<!-- /results -->

## 7. Next steps

- Close these blind spots and M16, and measure the new checks on a new, separately frozen set of mutants.
- Run the same regression on a commercial simulator and report it under that simulator's name.
- Report the design bugs upstream, each with its reproduction.
- Add the items listed as out of scope in [VPLAN](VPLAN.md).

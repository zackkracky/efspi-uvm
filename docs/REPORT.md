# EF_SPI UVM verification report

The tables in sections 1, 4 and 6 are written by `make report` from the JSON files in results/. No number in them is typed by hand.

## 1. Result

<!-- results:summary -->
| Result | Value |
| --- | --- |
| Regression | 49 of 49 runs as expected, 13 tests; 3 of the runs expect a documented design bug |
| Functional coverage | 100.0 % (206 of 206 bins) |
| Verification plan rows | 1 waived, 13 covered |
| Code coverage | line 100.0 %, branch 98.9 %, toggle 95.7 % |
| Mutants killed, first set, this testbench | 16 of 17 |
| Mutants killed, first set, vendor testbench | 7 of 17 |
| The same, first set, only mutants the vendor stimulus reaches | this testbench 11 of 12, vendor testbench 7 of 12 |
| Mutants killed, second set, this testbench | 10 of 12 |
| Mutants killed, second set, vendor testbench | 3 of 12 |
| The same, second set, only mutants the vendor stimulus reaches | this testbench 4 of 6, vendor testbench 3 of 6 |
<!-- /results -->

The design has bugs, which were found by reading the specification against the RTL and then confirmed in simulation. [BUG_LOG](BUG_LOG.md) lists them. Each has a reproduction that runs on Icarus Verilog without UVM (`make repro`). The vendor testbench passes even though BUG-05 and BUG-06 are present, and BUG-09 and BUG-10 explain why.

A passing regression does not mean that the design is free of bugs. The tests named `bugNN_test` expect the errors of one documented bug, and they fail if those errors stop appearing. BUG-07 and BUG-11 are tolerated by the checks in every test, so only `make repro` shows them.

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
- The reference model is derived from the datasheet and the register description, and uses no signal from inside the design. It is not independent of the design everywhere: where the specification is silent, it expects what the unmodified design was seen to do. [SPEC_ISSUES](SPEC_ISSUES.md) says for each case where the model takes its answer from. In those cases the testbench notices a change, but not that the behaviour itself is wrong.
- Two timing allowances were sized from the design: how long a byte may take to enter or leave a FIFO, and how long a flag may take to show. The specification gives no latency for either.
- Neither bus shows the exact clock in which a byte enters or leaves a FIFO. The model therefore keeps a range of possible FIFO levels while a byte moves, and the scoreboard accepts any value in that range.

To measure what the checks can catch, single faults (mutants) are put into copies of the design. A testbench kills a mutant when at least one of its runs fails. There are two sets, and each was frozen, with its hashes committed, before either testbench ran on it. The branches `measured-2026-12-27` and `measured-2` keep the single commits, because pull requests are squashed on `main`:

- The first set (M01 to M17) has one fault per bug class. It was measured with the checks as they were at the freeze.
- A review then found faults those checks could not see. The second set (N01 to N12) was frozen first, and the missing checks were written after that.

No check was changed after a set was measured, so a mutant that survives is reported as a survivor.

## 4. Measurements

### Regression

<!-- results:regression -->
| Test | Runs | Passed | Failing seeds | Checks that fired | Seconds |
| --- | --- | --- | --- | --- | --- |
| `hello_test` | 1 | 1 | - | - | 0.0 |
| `reg_reset_test` | 1 | 1 | - | - | 0.1 |
| `reg_bit_bash_test` | 1 | 1 | - | - | 0.9 |
| `smoke_test` | 2 | 2 | - | - | 1.0 |
| `fifo_test` | 3 | 3 | - | - | 8.3 |
| `irq_test` | 6 | 6 | - | - | 4.0 |
| `ctrl_test` | 3 | 3 | - | - | 13.5 |
| `addr_test` | 3 | 3 | - | - | 1.8 |
| `reset_test` | 6 | 6 | - | - | 12.7 |
| `bug05_test` | 1 | 1 | - | - | 0.8 |
| `bug06_test` | 1 | 1 | - | - | 0.2 |
| `bug08_test` | 1 | 1 | - | - | 0.5 |
| `random_test` | 20 | 20 | - | - | 100.4 |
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
| REG-05 | Addresses outside the register map | 3 of 3 | 100.0 % | covered |
| RST-01 | Reset during traffic | 7 of 7 | 100.0 % | covered |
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
| Toggle | 1253 of 1308 | 95.7 % |
<!-- /results -->

Power-up values are 0 in the coverage run, because random ones would count as toggles. The branch and toggle points it misses cannot be reached with legal traffic:

- `ef_util_lib.v:250`, the `else` of `if(~full_reg)`: line 198 already gates the write with `~full_reg`.
- `PADDR` bits 0 and 1: every access is word aligned. Bits 16 to 31: the design decodes only the lower 16.
- `PREADY` is tied to 1. The upper bits of `PRDATA` change only for the fixed `0xDEADBEEF` reply to a write-only address, and the missing ones are its zeros.
- `rst_n` of the clock gate cell: the APB wrapper leaves it unconnected (`EF_SPI_APB.v:67-73`).
- `shift_count[4]` in `spi_master.v`: the counter stops at 15.

### Mutants, first set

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
- Not reached by the vendor stimulus (no output changes in any vendor run): M08, M10, M11, M12, M13
<!-- /results -->

M16 survives both testbenches, and here that is a gap in the checks of this one. With M16, csb goes high between bytes although CTRL.SS stays 1. The SPI monitor reports csb rising inside a byte, but accepts it between two bytes, and the scoreboard never compares csb with SS. The check was added later, together with the second set, and it does fire on M16. The table keeps the result measured before that.

The kills do not all have the same quality. The vendor testbench kills M15 because a sequence fails, not because it compares received data with rx_en.

The vendor sequences never access the interrupt, threshold and flush registers, and they never select mode 1 ([VENDOR_TB_REVIEW](VENDOR_TB_REVIEW.md)). A kill rate over the whole set therefore mostly compares how much of the design each suite exercises. To separate that from the quality of the checks, `make reach` records the vendor stimulus once and replays it into every mutant. A mutant whose outputs never change in any vendor run cannot be killed by that suite, whatever it checks. The summary in section 1 gives the kills with and without those mutants.

The mutants that the vendor stimulus reaches and the vendor testbench still misses in this set have different causes:

- M07 and M09 show in STATUS, which the vendor model passes through unchecked (BUG-01).
- M02 and M16 change when MOSI and csb move, and no vendor check fires on that. This testbench misses M16 as well.
- M17 only shifts the phase of SCK before the first transfer, which no rule forbids. Reached does not mean that a run should have failed.

The comparison is not balanced in two other ways: this testbench has twice as many runs per mutant, and the mutants were chosen after the vendor testbench had been reviewed. The vendor testbench runs on Icarus Verilog and this one on Verilator, so the report compares kills and does not compare code coverage.

### Mutants, second set

<!-- results:killtable2 -->
| Mutant | Class | This testbench | Checks that fired | Vendor testbench | Checks that fired |
| --- | --- | --- | --- | --- | --- |
| N01 | interrupt line | killed (38 of 45 runs) | `SB_IRQ` | survived (0 of 18 runs) | - |
| N02 | interrupt line | killed (38 of 45 runs) | `SB_IRQ` | survived (0 of 18 runs) | - |
| N03 | chip select | killed (3 of 45 runs) | `SB_CSB` | survived (0 of 18 runs) | - |
| N04 | chip select | killed (15 of 45 runs) | `SB_STATUS`, `SB_CSB`, `SB_BUSY`, `SB_MOSI`, `SB_RXDATA`, `SB_SCK`, `SB_DONE`, `SPI_PARTIAL`, `SB_LEVEL`, `REF_STIM`, `SPI_IDLE` | survived (0 of 18 runs) | - |
| N05 | spi hold | killed (32 of 45 runs) | `SPI_HOLD` | survived (0 of 18 runs) | - |
| N06 | spi hold | killed (43 of 45 runs) | `SPI_HOLD` | survived (0 of 18 runs) | - |
| N07 | register decode | killed (3 of 45 runs) | `SB_STATUS`, `SB_BUSY`, `SB_REG`, `SB_LEVEL`, `SB_CSB`, `STALL`, `SB_DONE` | survived (0 of 18 runs) | - |
| N08 | register decode | killed (3 of 45 runs) | `SB_DONE`, `SB_STATUS`, `SB_BUSY`, `SB_REG`, `SB_SCK` | survived (0 of 18 runs) | - |
| N09 | reset during use | killed (6 of 45 runs) | `SB_REG`, `SB_IRQ`, `SB_FLAGS` | survived (0 of 18 runs) | - |
| N10 | reset during use | killed (6 of 45 runs) | `SB_STATUS`, `SB_LEVEL`, `SB_FLAGS`, `SB_IRQ` | killed (18 of 18 runs) | `bus_apb_monitor` |
| N11 | receive data | survived (0 of 45 runs) | - | killed (12 of 18 runs) | `scoreboard` |
| N12 | receive data | survived (0 of 45 runs) | - | killed (12 of 18 runs) | `scoreboard` |

- Killed by both testbenches: N10
- Killed by this testbench only: N01, N02, N03, N04, N05, N06, N07, N08, N09
- Killed by the vendor testbench only: N11, N12
- Killed by neither: none
- Not reached by the vendor stimulus (no output changes in any vendor run): N01, N02, N04, N07, N08, N09
<!-- /results -->

The set covers the areas where the review found the first version of the checks blind. Six of its mutants are faults that version was shown to miss (N01, N03, N05, N07, N09, N11), and the other six are variants of them. The same person wrote the mutants and then the checks, so this table shows that the gaps are closed. It does not measure how well the testbench finds unknown bugs.

N11 and N12 survive here because of the suite, not because of the check. They corrupt received data only at PR = 2 and 3, and random traffic does not receive at those values because of BUG-05. The test that does, `bug05_test`, is left out of the kill suite like the other `bugNN_test` tests. It fails on both mutants when it is run on them:

```bash
scripts/mutate.py --set mutants/set2 --only N11 --own bug05_test:1
```

The suite was fixed before the run, so the two stay survivors. The vendor testbench kills them because it receives at PR = 2, where its slave timing hides BUG-05 (BUG-09).

## 5. Limits

- The simulator is Verilator, which has two logic states. An unknown value does not propagate as X. Registers get random power-up values instead, so a missing reset can show up as a wrong value.
- Some constructs are not supported by the pinned tools. [TOOL_GAPS](TOOL_GAPS.md) lists each one with its workaround.
- For odd prescaler values the design divides by one less than the specification says (BUG-11). The model expects the wrong period, so the regression cannot find this bug.
- A bin says that a situation occurred, not that its result was checked. The bins for PR = 2 and 3 also fill with transmit-only traffic, and there is no cross of PR with rx_en or with the mode.
- One author wrote the model, the checks, the coverage and both mutant sets, so all of them can share a blind spot.
- CI runs a smoke subset. The full regression, the coverage and the kill tables were run locally at the commits in section 6.
- A full FIFO makes the design report the wrong level and threshold flags (BUG-07). The scoreboard accepts and counts those reads, so a second fault that looks exactly the same at 16 bytes would be missed.
- Received data is checked in random traffic from PR = 4 upwards, because BUG-05 corrupts it at 2 and 3. `bug05_test` covers those two values.
- The mutants were chosen for this project from the RTL. They are not a random sample, so a kill rate compares two testbenches on this set only and does not predict how many real bugs either would find.
- Every mutant was shown to differ from the original in a separate bench, so a survivor is a miss and not an equivalent design.
- Icarus has four logic states and Verilator two. The vendor APB monitor reports an unknown read value as an error, which can kill a mutant that this testbench sees only as a wrong value.
- Only one parameter set was verified: an 8-bit prescaler and 16-entry FIFOs.
- Error injection, crosses of clock divider and mode, and gate-level simulation are out of scope.

### Blind spots found by review

After the first kill table was complete, the checks were reviewed for faults they could not see. Each suspicion
was tried as a fault in a scratch copy of the design, and all 40 runs of the suite passed with every one of them.
These checks were added:

| Fault that went unnoticed | Check added | Mutants |
|---|---|---|
| IRQ is high only during APB transfers | `SB_IRQ` compares the line with the model in every clock | N01, N02 |
| csb goes low while CTRL.SS = 0 | `SB_CSB` compares csb with SS in every clock | N03, N04, M16 |
| MOSI glitches one clock after the sampling edge | `SPI_HOLD` covers the time up to the next shift edge | N05, N06 |
| CTRL is also written at 0x2c | `addr_test` writes one address bit away from every register | N07, N08 |
| IM keeps its value through a reset | `reset_test` resets at random moments during traffic | N09, N10 |
| RXDATA has further wrong bits at PR = 2 and 3 | `bug05_test` accepts only a byte that is exactly one bit late | N11, N12 |

## 6. Commits and tool versions

<!-- results:versions -->
| File | Command | Commit | Date |
| --- | --- | --- | --- |
| results/regress.json | `regress.py --bin build/sim/sim --jobs 8 --json results/regress.json hello_test:1 reg_reset_test:1 reg_bit_bash_test:1 smoke_test:1-2 fifo_test:1-3 irq_test:1-6 ctrl_test:1-3 addr_test:1-3 reset_test:1-6 bug05_test:1 bug06_test:1 bug08_test:1 random_test:1-20` | `feb0a7c415fa` | 2026-12-27 18:35 UTC |
| results/coverage.json | `coverage.py build/covlogs/*.dat --json results/coverage.json` | `feb0a7c415fa` | 2026-12-27 18:37 UTC |
| results/killtable.json | `mutate.py --own reg_reset_test:1 reg_bit_bash_test:1 smoke_test:1-2 fifo_test:1-3 irq_test:1-6 ctrl_test:1-3 random_test:1-20 --vendor spi_pr_test:1-6 MOSI_stress_test:1-3 MISO_stress_test:1-3 MISO_MOSI_test:1-3 spi_rx_dis_test:1-3 --jobs 12 --json results/killtable.json` | `10326983ba3a` | 2026-12-27 01:28 UTC |
| results/killtable2.json | `mutate.py --set mutants/set2 --own reg_reset_test:1 reg_bit_bash_test:1 smoke_test:1-2 fifo_test:1-3 irq_test:1-6 ctrl_test:1-3 addr_test:1-3 reset_test:1-6 random_test:1-20 --vendor spi_pr_test:1-6 MOSI_stress_test:1-3 MISO_stress_test:1-3 MISO_MOSI_test:1-3 spi_rx_dis_test:1-3 --jobs 10 --json results/killtable2.json` | `feb0a7c415fa` | 2026-12-27 19:26 UTC |
| results/reach.json | `reach.py --set mutants mutants/set2 --vendor spi_pr_test:1-6 MOSI_stress_test:1-3 MISO_stress_test:1-3 MISO_MOSI_test:1-3 spi_rx_dis_test:1-3 --jobs 12 --json results/reach.json` | `24f8f4dbd0ec` | 2026-12-28 12:30 UTC |

| Tool | Version |
| --- | --- |
| verilator | Verilator 5.054 2026-11-01 rev v5.054 |
| uvm | verilator/uvm 656f20d (IEEE 1800.2-2020) |
| z3 | Z3 version 5.3.3 - 64 bit - build hashcode 430d19e697e2ec9bad79ff210d41b4a7a5fcfa3e |
| iverilog | Icarus Verilog version 12.0 (stable) () |
| python | 3.14.4 |

The files above were measured at different commits.
<!-- /results -->

## 7. Next steps

- Add `bug05_test` to the kill suite, and measure it on a new set of mutants that somebody else writes.
- Run the same regression on a commercial simulator and report it under that simulator's name.
- Report the design bugs upstream, each with its reproduction.
- Add the items listed as out of scope in [VPLAN](VPLAN.md).

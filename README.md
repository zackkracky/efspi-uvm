# efspi-uvm

[![ci](https://github.com/zackkracky/efspi-uvm/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/zackkracky/efspi-uvm/actions/workflows/ci.yml)

SystemVerilog UVM environment for the efabless [EF_SPI](https://github.com/efabless/EF_SPI) SPI
controller (APB wrapper), built and run entirely on open-source tools.
It checks every bus read, every SPI byte, and the interrupt and chip-select lines in every clock
against a model derived from the specification, and is measured on the same injected faults as the vendor's own testbench.

## Results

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

Coverage per plan row, method and limits are in the [report](docs/REPORT.md). The same data is on the
[results site](https://zackkracky.github.io/efspi-uvm/).

## Environment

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

| Part | What it does |
|---|---|
| `tb/agents/apb` | APB driver, monitor and register adapter; four protocol assertions in `apb_if.sv` |
| `tb/agents/spi` | Reactive slave for all four modes; the monitor checks idle level, hold and frame length |
| `tb/refmodel` | Spec-derived model, no internal signals; where the spec is silent it expects the observed behaviour ([list](docs/SPEC_ISSUES.md)): bytes, FIFO occupancy as a range while a byte moves, sticky interrupt flags |
| `tb/env` | Scoreboard, virtual sequencer, environment |
| `tb/cov` | Covergroups, each mapped to a row of [VPLAN](docs/VPLAN.md) |
| `tb/ral` | Register model, generated from `EF_SPI.yaml` |
| `tb/seqs`, `tb/tests` | Virtual sequences, and the tests that choose them |

## Findings

Found by reading the spec against the RTL, then reproduced without UVM (`make repro`). `bug05_test`,
`bug06_test` and `bug08_test` pass only while the testbench still reports the bug. The scoreboard tolerates BUG-07 and
BUG-11, so there only `make repro` compares with the specified value.

| ID | Finding |
|---|---|
| [BUG-05](docs/bugs/BUG-05-dut-rx-corrupt-at-pr-2-3.md) | Received bytes are one bit late at PR = 2 and 3; PR = 2 is the reset value |
| [BUG-06](docs/bugs/BUG-06-dut-sck-idle-level-after-reset.md) | SCK idles high after reset, so the first transfer in modes 0 and 1 is misframed |
| [BUG-07](docs/bugs/BUG-07-dut-fifo-level-wraps-when-full.md) | FIFO level reads 0 when full, which inverts the threshold flags |
| [BUG-08](docs/bugs/BUG-08-dut-byte-lost-on-empty-read.md) | Reading an empty RX FIFO in the clock a byte arrives loses the byte |
| [BUG-11](docs/bugs/BUG-11-dut-odd-prescaler-too-fast.md) | An odd PR gives the SCK period of the even value below, up to 1.5 times too fast |

The vendor testbench passes despite the first two;
[BUG-09](docs/bugs/BUG-09-vtb-miso-driven-on-sampling-edge.md) and
[BUG-10](docs/bugs/BUG-10-vtb-mode-1-excluded.md) show why. Every entry is in the
[bug log](docs/BUG_LOG.md); spec ambiguities are in [SPEC_ISSUES](docs/SPEC_ISSUES.md).

### Which mutants each testbench kills

The first set has one fault per bug class. M16 showed a gap in the checks, and a review found six more. The
checks for them were written after a second set of faults was frozen.

**First set**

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

**Second set**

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

N11 and N12 show only at PR = 2 and 3. `bug05_test` detects both, but it is not part of the kill suite; the
[report](docs/REPORT.md) has the details.

## Device under test

efabless [EF_SPI](https://github.com/efabless/EF_SPI) at a pinned commit, vendored unmodified in dut/ (see dut/UPSTREAM.md).

## Toolchain

| Job | Tool |
|---|---|
| Simulator | Verilator 5.054 (with Z3 for constrained random) |
| UVM library | github.com/verilator/uvm, IEEE 1800.2-2020 (Accellera 2020.3.1) |
| Register model | PeakRDL-uvm, generated from the vendor register description |
| Vendor testbench | cocotb + uvm-python on Icarus Verilog 12.0 |

Exact versions and commits are recorded with every result in results/.

## Reproduce

```bash
make lint                          # vendored RTL (warnings recorded) and tb/ (any warning fails)
make sim TEST=smoke_test SEED=1    # build once, run one test
make regress N=20                  # whole suite in parallel, 20 random seeds
make cov N=20                      # the same suite with functional and code coverage
make killtable                     # both testbenches on every mutant of the first set
make killtable2                    # the same for the second set
make reach                         # which mutants the vendor stimulus can see at all
make repro                         # the DUT bugs above, on Icarus Verilog
make vendor-tb                     # upstream cocotb testbench at its pinned commits
```

`make help` lists every target. Each tool path is a variable, so a different install works without
editing anything: `make lint VERILATOR=/usr/bin/verilator`. Versions and build steps are in
[TOOLCHAIN](docs/TOOLCHAIN.md); what the tools do not support is in [TOOL_GAPS](docs/TOOL_GAPS.md).

## Repository layout

| Path | Content |
|---|---|
| dut/ | Vendored upstream RTL, unmodified, with hashes |
| tb/ | The UVM environment, see above |
| mutants/ | Frozen fault patches and their hashes |
| results/ | JSON written by the scripts; every number shown comes from here |
| scripts/ | Regression, coverage, mutation, report, site, register model, vendoring, bug reproductions |
| vendor_tb/ | Fetches the upstream cocotb testbench at pinned commits and runs it; no copy of their code |
| docs/ | Verification plan, vendor TB review, spec issues, bug log, tool gaps, toolchain, report |

## Licence

Apache-2.0 for original code. Vendored files keep their own licences, see NOTICE.

# efspi-uvm

[![ci](https://github.com/zackkracky/efspi-uvm/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/zackkracky/efspi-uvm/actions/workflows/ci.yml)

SystemVerilog UVM environment for the efabless [EF_SPI](https://github.com/efabless/EF_SPI) SPI
controller (APB wrapper), built and run entirely on open-source tools.
It checks every bus read, the interrupt line and every SPI byte against a model written from the
datasheet, and is measured on the same injected faults as the vendor's own testbench.

## Results

<!-- results:summary -->
| Result | Value |
| --- | --- |
| Regression | Not run yet: results/regress.json does not exist. |
| Coverage | Not run yet: results/coverage.json does not exist. |
| Mutants killed | Not run yet: results/killtable.json does not exist. |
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
| `tb/refmodel` | Spec-only model: bytes, FIFO occupancy as a range while a byte moves, sticky interrupt flags |
| `tb/env` | Scoreboard, virtual sequencer, environment |
| `tb/cov` | Covergroups, each mapped to a row of [VPLAN](docs/VPLAN.md) |
| `tb/ral` | Register model, generated from `EF_SPI.yaml` |
| `tb/seqs`, `tb/tests` | Virtual sequences, and the tests that choose them |

## Findings

Found by reading the spec against the RTL, then reproduced without UVM (`make repro`). `bug05_test`,
`bug06_test` and `bug08_test` pass only while the testbench still reports the bug.

| ID | Finding |
|---|---|
| [BUG-05](docs/bugs/BUG-05-dut-rx-corrupt-at-pr-2-3.md) | Received bytes are one bit late at PR = 2 and 3; PR = 2 is the reset value |
| [BUG-06](docs/bugs/BUG-06-dut-sck-idle-level-after-reset.md) | SCK idles high after reset, so the first transfer in modes 0 and 1 is misframed |
| [BUG-07](docs/bugs/BUG-07-dut-fifo-level-wraps-when-full.md) | FIFO level reads 0 when full, which inverts the threshold flags |
| [BUG-08](docs/bugs/BUG-08-dut-byte-lost-on-empty-read.md) | Reading an empty RX FIFO in the clock a byte arrives loses the byte |

The vendor testbench passes despite the first two;
[BUG-09](docs/bugs/BUG-09-vtb-miso-driven-on-sampling-edge.md) and
[BUG-10](docs/bugs/BUG-10-vtb-mode-1-excluded.md) show why. Every entry is in the
[bug log](docs/BUG_LOG.md); spec ambiguities are in [SPEC_ISSUES](docs/SPEC_ISSUES.md).

### Which mutants each testbench kills

<!-- results:killtable -->
Not run yet: results/killtable.json does not exist.
<!-- /results -->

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
make killtable                     # both testbenches on every mutant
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

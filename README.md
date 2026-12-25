# efspi-uvm

[![ci](https://github.com/zackkracky/efspi-uvm/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/zackkracky/efspi-uvm/actions/workflows/ci.yml)

SystemVerilog UVM environment for the efabless EF_SPI SPI controller (APB wrapper), on open-source tools.
Status: toolchain, register model generation and spec review are in place; the UVM testbench is next.
No coverage or kill-rate results yet.

## Results

<!-- results-begin -->
No results yet. This table is generated from results/ by `make report`.
<!-- results-end -->

## Findings so far

Found by reading the spec against the RTL, then reproduced in simulation without UVM (`make repro`).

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

## Device under test

efabless [EF_SPI](https://github.com/efabless/EF_SPI) at a pinned commit, vendored unmodified in dut/ (see dut/UPSTREAM.md).

## Toolchain (selected in M0)

| Job | Tool |
|---|---|
| Simulator | Verilator 5.054 (with Z3 for constrained random) |
| UVM library | github.com/verilator/uvm, IEEE 1800.2-2020 (Accellera 2020.3.1) |
| Register model | PeakRDL-uvm, generated from the vendor register description |
| Vendor testbench | cocotb + uvm-python on Icarus Verilog 12.0 |

Exact versions and commits are recorded with every result in results/.

## Reproduce

```bash
make lint        # Verilator lint: vendored RTL (warnings recorded) and the testbench (-Wall)
make dut-check   # dut/ against the SHA-256 hashes in dut/UPSTREAM.md
make repro       # the DUT bugs above, on Icarus Verilog
make ral         # UVM register model from EF_SPI.yaml, written to tb/ral
make vendor-tb   # upstream cocotb testbench, fetched at its pinned commits and run locally
```

`make help` lists every target. Each tool path is a variable, so a different install works without
editing anything: `make lint VERILATOR=/usr/bin/verilator`. Versions and build steps are in
docs/TOOLCHAIN.md. `make sim`, `make regress` and the result targets arrive with the testbench.

## Repository layout

| Path | Content |
|---|---|
| dut/ | Vendored upstream RTL, unmodified, with hashes |
| Makefile | Entry points for lint, simulation, coverage, results |
| scripts/ | Pinned vendoring and hash check, register model generation, bug reproductions |
| vendor_tb/ | Fetches the upstream cocotb testbench at pinned commits and runs it; no copy of their code |
| docs/ | Verification plan, vendor TB review, spec issues, bug log, tool gaps, toolchain, report |

## Licence

Apache-2.0 for original code. Vendored files keep their own licences, see NOTICE.

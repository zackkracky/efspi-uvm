# efspi-uvm

[![ci](https://github.com/zackkracky/efspi-uvm/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/zackkracky/efspi-uvm/actions/workflows/ci.yml)

SystemVerilog UVM environment for the efabless EF_SPI SPI controller (APB wrapper), on open-source tools.
Status: toolchain bring-up (milestone M0). No verification results yet.

## Results

<!-- results-begin -->
No results yet. This table is generated from results/ by `make report`.
<!-- results-end -->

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

## Repository layout

| Path | Content |
|---|---|
| dut/ | Vendored upstream RTL, unmodified, with hashes |
| scripts/ | Tooling; today: vendor.sh (pinned vendoring and hash check) |
| docs/ | Verification plan, vendor TB review, spec issues, bug log, tool gaps, report |

## Licence

Apache-2.0 for original code. Vendored files keep their own licences, see NOTICE.

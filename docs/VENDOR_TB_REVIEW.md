# Vendor testbench review

Subject: efabless EF_SPI `verify/uvm-python` at commit 33584f0, with EF_UVM at 2d5b1e3.
Purpose: know what the vendor testbench checks before comparing kill rates, so the comparison is fair in both directions.

## How it was run
- Upstream flow: `verify/uvm-python/Makefile` includes `EF_UVM/Makefile.test`, which runs
  `iverilog` and `vvp` inside the `efabless/dv:cocotb` container (`Makefile.test:42` and `:53`) and
  reads the cocotb VPI path from a `docker run` (`:18`). The same Makefile clones EF_UVM from its
  default branch, unpinned, when the directory is absent (`Makefile:52-55`).
- Flow used here and why: Docker is installed on neither host, and an unpinned clone cannot be
  compared against over time, so `vendor_tb/run.sh` fetches EF_SPI 33584f0, EF_IP_UTIL a2b3fb6 and
  EF_UVM 2d5b1e3, each checked after checkout, and runs those same two commands natively. EF_UVM is
  placed before the Makefile would clone it, so the unpinned clone never happens. Two deviations,
  both forced by leaving the container: the VPI library path comes from `cocotb-config --lib-dir`,
  and `COCOTB_RESULTS_FILE` is exported rather than passed as a bare `vvp` argument, where only
  `+plusargs` reach the simulation.
- Tool and package versions: Icarus Verilog 12.0 (stable), Python 3.14.4, cocotb 1.9.2, uvm-python
  0.4.0, cocotb-coverage 1.2.0, cocotb-bus 0.2.1, tabulate 0.9.0, PyYAML 6.0.4. Pins are in
  `vendor_tb/requirements.txt`, the resolved set including transitive packages in
  `vendor_tb/work/pip-freeze.txt` after a run. `tabulate` is imported by `EF_UVM/ip_logger.py:12`
  but is listed in no upstream requirements file.
- Tests run and results: all five tests in `verify/uvm-python/Makefile:35`, seed 1 (`RANDOM_SEED`),
  in both clock configurations. Every run: `** UVM TEST PASSED **`, 0 UVM_ERROR, 0 UVM_FATAL.

| Test | as shipped: end ns / UVM_WARNING | `-DCLKG_GENERIC`: end ns / UVM_WARNING |
|---|---|---|
| MISO_MOSI_test | 1125130 / 505 | 1125250 / 505 |
| MISO_stress_test | 135810 / 162 | 142530 / 144 |
| MOSI_stress_test | 238810 / 437 | 241630 / 444 |
| spi_pr_test | 145950 / 43 | 123850 / 39 |
| spi_rx_dis_test | 915130 / 504 | 915190 / 504 |

End times and warning counts differ between the two columns, so the define does reach the RTL
rather than being a no-op. Both configurations pass, which is what settled the gated choice in
docs/VPLAN.md. One seed per cell; nothing here is a multi-seed result.

## Architecture
- Components and how they connect: 
- What is generic (EF_UVM) and what is SPI-specific: 

## Stimulus
- Sequences and what each one drives: 
- Randomisation: what is random, what is fixed: 

## Checking
- Reference model: what it predicts, from which source: 
- Scoreboard: what is compared, what is not: 
- Pass/fail criterion of a test: upstream greps the run log for `UVM TEST FAIL`, then for
  `UVM TEST PASSED`, and calls anything else unknown (`Makefile.test:55-64`). The `vvp` exit code
  is not part of the verdict, so `vendor_tb/run.sh` reports both and treats unknown as a failure.

## Coverage
- Coverage model and what it samples: 
- What it does not cover: 

## Gaps and risks for the kill-table comparison
- 

## Ideas worth reusing (method only, no code)
- 

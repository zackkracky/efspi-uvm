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
- Components and how they connect: a bus agent (APB, AHB-Lite or Wishbone) and an SPI agent each
  feed the reference model and the scoreboard. The reference model sends its predictions to the
  scoreboard, which compares three queue pairs: bus reads, IRQ edges, SPI bytes.
- What is generic (EF_UVM) and what is SPI-specific: EF_UVM holds the bus agents, the register
  model built from the YAML (`bus_regs.py`), scoreboard, base test and bus coverage. The SPI side
  adds driver, monitor, reference model, coverage and sequences through factory overrides in
  `spi_base_test` (`test_lib.py`).

## Stimulus
- Sequences and what each one drives: `configure_spi_seq` writes GCLK = 1 and one CFG value. The
  tests then write TXDATA and read RXDATA (MISO_MOSI, spi_pr), write only (MOSI_stress, rx_dis), or
  write 0x00 and read RXDATA in about 70 % of iterations (MISO_stress).
- Registers never accessed by a sequence: IM, IC, MIS, RIS, both FIFO LEVEL, THRESHOLD and FLUSH.
- Randomisation: data bytes, CFG (three of four modes, BUG-10) and, in spi_pr_test, PR from 2 to 9.
  All other tests run at the reset value PR = 2. The data constraints exclude 0xff in both
  directions (`data < (1 << 8) - 1`, `spi_item.py:21`).
- One mode per run: CFG is written once. At seed 1 all five tests run mode 0.
- MISO timing: the driver changes MISO on the sampling edge in modes 0, 2 and 3 (BUG-09).

## Checking
- Reference model: TX and RX FIFO contents as two queues of 16, and register values from the last
  write. STATUS and RIS are passed through from the DUT (BUG-01), rx_en is ignored (BUG-02), and
  `set_ris_reg` is an empty stub, so no interrupt is ever predicted.
- Scoreboard: compares RXDATA and register reads, and MOSI and MISO bytes. The model's MISO is the
  value the monitor saw, so RX errors are caught only through RXDATA reads. A test with fewer than
  50 compares fails.
- Protocol: the monitor checks the SCK period against PR rounded down to an even number
  (`spi_monitor.py:101-103`), which matches the RTL and not the spec (BUG-11).
- Pass/fail criterion of a test: upstream greps the run log for `UVM TEST FAIL`, then for
  `UVM TEST PASSED`, and calls anything else unknown (`Makefile.test:55-64`). The `vvp` exit code
  is not part of the verdict, so `vendor_tb/run.sh` reports both and treats unknown as a failure.

## Coverage
- Coverage model and what it samples: register reads and writes by value, IRQ edge x IM, MISO and
  MOSI in three ranges, CPOL, CPHA, their cross, and PR in two ranges.
- What it does not cover: FIFO level, thresholds, flush, STATUS flags, mode x data. The CPOL x CPHA
  cross cannot be filled because mode 1 is never run.

## Gaps and risks for the kill-table comparison
- One seed covers one mode. In all five tests seed 1 writes CFG = 0, seed 2 writes 1 and seed 3 writes 3,
  so the kill table runs seeds 1 to 3 of every test, and 1 to 6 of `spi_pr_test`, which also picks PR.
  All 60 runs of seeds 1 to 12 pass on the unmodified design with `CLKG_GENERIC`.
- Some mutants change no output at all under its stimulus, so it cannot kill them. `make reach` measures
  which ones, and the report gives the kill numbers with and without them.
- Level and threshold faults can still show in STATUS, which its sequences poll. The model passes STATUS
  through (BUG-01), so there the cause is missing checking and not missing stimulus.
- Mutants on the MISO sampling point may be hidden by BUG-09.
- In the other direction, its monitor checks the SCK period on every transfer, so prescaler mutants
  are a fair test of this repository's own SCK check.
- A run stops at 3 UVM_ERROR (`base_test.py:74`), so error counts are not comparable; only killed or
  survived is.

## Ideas worth reusing (method only, no code)
- A minimum number of compares per test, so a run that checks nothing cannot pass.
- An SCK period check in the monitor, independent of the data path.

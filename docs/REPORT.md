# EF_SPI UVM verification report

The tables in sections 1, 4 and 6 are written by `make report` from the JSON files in results/. No number in them is typed by hand.

## 1. Result

<!-- results:summary -->
| Result | Value |
| --- | --- |
| Regression | Not run yet: results/regress.json does not exist. |
| Coverage | Not run yet: results/coverage.json does not exist. |
| Mutants killed | Not run yet: results/killtable.json does not exist. |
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
Not run yet: results/regress.json does not exist.
<!-- /results -->

### Coverage by verification plan row

The rows are defined in [VPLAN](VPLAN.md).

<!-- results:coverage -->
Not run yet: results/coverage.json does not exist.
<!-- /results -->

Power-up values are 0 in the coverage run, because random ones would count as toggles. The branch and toggle points it misses cannot be reached with legal traffic:

- `ef_util_lib.v:250`, the `else` of `if(~full_reg)`: line 198 already gates the write with `~full_reg`.
- `PADDR` bits 0, 1, 5 to 7 and 16 to 31: no register address uses them.
- `PREADY` is tied to 1. The upper bits of `PRDATA` change only for the fixed `0xDEADBEEF` reply to a write-only address, and the missing ones are its zeros.
- `rst_n` of the clock gate cell: the APB wrapper leaves it unconnected (`EF_SPI_APB.v:67-73`).
- `shift_count[4]` in `spi_master.v`: the counter stops at 15.

### Mutants

<!-- results:killtable -->
Not run yet: results/killtable.json does not exist.
<!-- /results -->

The vendor sequences never access the interrupt, threshold and flush registers, and they never select mode 1 ([VENDOR_TB_REVIEW](VENDOR_TB_REVIEW.md)). When a vendor run lets a mutant in one of those areas survive, the cause is missing stimulus. The vendor testbench runs on Icarus Verilog and this one on Verilator, so the report compares kills and does not compare code coverage.

## 5. Limits

- The simulator is Verilator, which has two logic states. An unknown value does not propagate as X. Registers get random power-up values instead, so a missing reset can show up as a wrong value.
- Some constructs are not supported by the pinned tools. [TOOL_GAPS](TOOL_GAPS.md) lists each one with its workaround.
- For odd prescaler values the design divides by one less than the specification says. The SCK check accepts this, and SPEC_ISSUES SI-03 records the waiver.
- A full FIFO makes the design report the wrong level and threshold flags (BUG-07). The scoreboard accepts and counts those reads, so a second fault that looks exactly the same at 16 bytes would be missed.
- Received data is checked in random traffic from PR = 4 upwards, because BUG-05 corrupts it at 2 and 3. `bug05_test` covers those two values.
- Only one parameter set was verified: an 8-bit prescaler and 16-entry FIFOs.
- Error injection, crosses of clock divider and mode, and gate-level simulation are out of scope.

## 6. Commits and tool versions

<!-- results:versions -->
Not run yet: results/ is empty.
<!-- /results -->

## 7. Next steps

- Run the same regression on a commercial simulator and report it under that simulator's name.
- Report the design bugs upstream, each with its reproduction.
- Add the items listed as out of scope in [VPLAN](VPLAN.md).

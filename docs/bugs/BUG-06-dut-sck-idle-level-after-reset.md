# BUG-06: SCK idles high after reset until the prescaler runs, which breaks the first CPOL = 0 transfer

| Field | Value |
|---|---|
| ID | BUG-06 |
| Date found | 2026-12-25 |
| Class | DUT bug |
| Status | confirmed (simulation and code path) |
| Severity | high: the first transfer after reset is misframed in modes 0 and 1 |
| Where | `dut/EF_SPI/hdl/rtl/spi_master.v:129`, `:174-184` |
| Found by | code review, then `make repro CASE=sck_idle` |
| Upstream issue | none |

## Summary

SCK resets to 1 whatever CPOL is, and only takes the CPOL level on a prescaler pulse. Pulses need
CTRL.enable, so firmware that sets SS and enable together and then writes TXDATA starts its first
transfer with SCK at the wrong level.

## Expected

README.md at 33584f0, CFG bit 0: `SPI Clock Polarity`. SCK rests at CPOL whenever the slave is
selected and no transfer is running, so a CPOL = 0 slave sees 8 sampling edges per byte.

## Actual

CFG written, then CTRL = 0x7 (SS, enable, rx_en), then TXDATA = 0xa5; slave byte 0x96; PR = 4:

| Mode | Slave receives | RXDATA | Sampling edges |
|---|---|---|---|
| 0 (CPOL 0, CPHA 0) | 0xa5 | 0x2d, expected 0x96 | 8 |
| 1 (CPOL 0, CPHA 1) | 0xd2, expected 0xa5 | 0x4b, expected 0x96 | 9 |
| 2 (CPOL 1, CPHA 0) | 0xa5 | 0x96 | 8 |
| 3 (CPOL 1, CPHA 1) | 0xa5 | 0x96 | 8 |

In mode 0 the falling edge from 1 to 0 with chip select low makes the slave shift once too early.
In mode 1 that same edge is a sampling edge, so the slave is one bit out of step.

If the core runs for 600 clocks with enable set and SS released before SS is asserted, modes 0 and
1 are correct too.

## Evidence

```verilog
// spi_master.v:129, reset branch
         sclk  <= 1;
// spi_master.v:175-184
         if(pulse) begin
            ...
            end else begin
               sclk <= CPOL;
```

- `sck_idle` gives 4 mismatches, identical on Icarus Verilog 12.0 and Verilator 5.054, with and
  without `CLKG_GENERIC`.
- The vendor testbench leaves mode 1 out (BUG-10). Put back at PR = 4, MISO_stress_test seed 1
  stops at 3 UVM_ERROR. With SCK settled before SS is asserted, the same run passes with 0.

## Reproduce

```bash
make repro CASE=sck_idle
```

## Impact

The first byte after reset, or after a CPOL change made while the core is disabled. In mode 1 the
slave stays one bit off until chip select is released. VPLAN SPI-01 and SPI-02.

## Resolution

Nothing changes in `dut/`. Firmware workaround: set enable with SS = 0, wait until SCK has settled,
then set SS. The configure sequence does the same, and a directed test without the wait is an
expected failure. The wait can be up to 256 clocks at CDW = 8, because the prescaler counter runs
freely while enable is 0 and has to wrap first. Worth filing upstream.

## Cross-references

VPLAN SPI-01, SPI-02, SPI-03; BUG-10.

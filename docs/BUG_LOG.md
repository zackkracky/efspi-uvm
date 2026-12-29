# Bug log

Suspected DUT bugs and testbench bugs found during verification. A suspected DUT bug is logged here whether or not it turns out to be one.

Classification: `DUT bug`, `TB bug (own)`, `TB bug (vendor)`, `spec ambiguity` (cross-reference docs/SPEC_ISSUES.md), `tool gap` (cross-reference docs/TOOL_GAPS.md).

Each entry has its own file in docs/bugs/ with the spec wording, evidence, reproduction, impact and resolution. New entries start from docs/bugs/TEMPLATE.md; this table is the index and carries no detail of its own.

| ID | Date | Class | Status | Severity | Summary | Where | Upstream issue |
|---|---|---|---|---|---|---|---|
| [BUG-01](bugs/BUG-01-vtb-status-ris-reads-unchecked.md) | 2026-12-05 | TB bug (vendor) | confirmed (code path) | high | Reference model forwards STATUS and RIS reads to the scoreboard unchanged, so they match by construction | spi_ref_model.py:96-101 | none |
| [BUG-02](bugs/BUG-02-vtb-refmodel-ignores-rx-en.md) | 2026-12-05 | TB bug (vendor) | confirmed (simulation and code path) | medium | Reference model stores received bytes with CTRL.rx_en clear; 484 rejected bytes in spi_rx_dis_test | spi_ref_model.py:122-127 | none |
| [BUG-03](bugs/BUG-03-vtb-empty-rx-read-substitutes-x.md) | 2026-12-05 | TB bug (vendor) | latent | low | RXDATA read on an empty model FIFO forwards a fixed X pattern as the prediction | spi_ref_model.py:102-107 | none |
| [BUG-04](bugs/BUG-04-vtb-fifo-depth-hardcoded.md) | 2026-12-05 | TB bug (vendor) | latent | low | FIFO models sized with a literal 16 instead of 2^FAW | spi_ref_model.py:36-37 | none |
| [BUG-05](bugs/BUG-05-dut-rx-corrupt-at-pr-2-3.md) | 2026-12-25 | DUT bug | confirmed (simulation and code path) | high | Received bytes are one bit late at PR = 2 and 3; PR = 2 is the reset value | spi_master.v:242-244 | none |
| [BUG-06](bugs/BUG-06-dut-sck-idle-level-after-reset.md) | 2026-12-25 | DUT bug | confirmed (simulation and code path) | high | SCK idles high after reset whatever CPOL is; first transfer misframed in modes 0 and 1 | spi_master.v:129 | none |
| [BUG-07](bugs/BUG-07-dut-fifo-level-wraps-when-full.md) | 2026-12-25 | DUT bug | confirmed (simulation and code path) | medium | FIFO level reads 0 when full, so TX_B and RX_A are inverted | ef_util_lib.v:183 | none |
| [BUG-08](bugs/BUG-08-dut-byte-lost-on-empty-read.md) | 2026-12-25 | DUT bug | confirmed (simulation and code path) | low | RXDATA read on an empty FIFO in the clock a byte arrives loses the byte | ef_util_lib.v:258-261 | none |
| [BUG-09](bugs/BUG-09-vtb-miso-driven-on-sampling-edge.md) | 2026-12-25 | TB bug (vendor) | confirmed (simulation and code path) | high | SPI driver changes MISO on the sampling edge, which hides BUG-05 | spi_driver.py:31-35 | none |
| [BUG-10](bugs/BUG-10-vtb-mode-1-excluded.md) | 2026-12-25 | TB bug (vendor) | confirmed (simulation and code path) | medium | Configuration never selects mode 1, which fails when enabled because of BUG-06 | configure_spi_seq.py:27-28 | none |
| [BUG-11](bugs/BUG-11-dut-odd-prescaler-too-fast.md) | 2026-12-28 | DUT bug | confirmed (simulation and code path) | medium | Odd PR values give the SCK period of the even value below, up to 1.5 times too fast | spi_master.v:76 | none |

Vendor paths are under `verify/uvm-python/` at EF_SPI 33584f0. DUT paths are under `dut/`.
The DUT entries are reproduced by `make repro`, without UVM, on Icarus Verilog.

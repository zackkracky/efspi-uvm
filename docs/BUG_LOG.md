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

Vendor paths are under `verify/uvm-python/` at EF_SPI 33584f0. No DUT bug has been found so far.

# Spec issues

Ambiguities or contradictions between EF_SPI.pdf, EF_SPI.yaml and README.md at the pinned commit (33584f0).
Each entry: what the spec says (with location), why it is ambiguous, what the RTL does (observed through the bus, not read off internals for the model), resolution used by the reference model, upstream issue link if filed.

Status: `candidate` (not yet checked), `confirmed`, `not an issue`.

## SI-01 Register table mode column
- Status: candidate (check in M1)
- Spec: README register table gives mode "w" for CFG, CTRL, PR, IM, MIS, RIS, IC, GCLK, FIFO THRESHOLD and FLUSH; "r" for RXDATA, STATUS, FIFO LEVEL.
- Ambiguity: "w" may mean "writable (read/write)" rather than write-only. RIS and MIS are status registers; the MIS description itself says "A write has no effect", which contradicts mode "w".
- RTL behaviour: TBD
- Model resolution: TBD
- Upstream issue: none

## Entry template
## SI-NN Title
- Status:
- Spec:
- Ambiguity:
- RTL behaviour:
- Model resolution:
- Upstream issue:

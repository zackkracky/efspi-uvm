# BUG-NN: one-line title

Copy this file to `docs/bugs/BUG-NN-short-slug.md`, fill every section, and add a row to
`docs/BUG_LOG.md`. A suspected DUT bug is logged whether or not it turns out to be one.
Nothing in `dut/` or in the vendor testbench is ever edited to resolve an entry.

| Field | Value |
|---|---|
| ID | BUG-NN |
| Date found | YYYY-MM-DD |
| Class | `DUT bug`, `TB bug (own)`, `TB bug (vendor)`, `spec ambiguity` (also in SPEC_ISSUES.md), `tool gap` (also in TOOL_GAPS.md) |
| Status | `suspected`, `confirmed`, `latent` (shown by the code path, never triggered in a run), `fixed`, `not a bug`, `waived` |
| Severity | `high`, `medium`, `low`: the effect on verification results, stated in Impact |
| Where | `path/file:line` at the pinned commit (DUT 33584f0, EF_IP_UTIL a2b3fb6, EF_UVM 2d5b1e3) |
| Found by | the check that fired, or the method: code review, log triage, mutant, waveform |
| Upstream issue | none, or the link once I have filed it |

## Summary

Two or three sentences: what is wrong and where.

## Expected

What should happen, quoted from the spec with its location (EF_SPI.pdf, EF_SPI.yaml or README.md
at 33584f0). For a testbench bug: what a correct checker would do. Never filled from RTL behaviour.

## Actual

What happens instead, observed in a run or shown by the code path.

## Evidence

Code: `file:line` with the lines that matter. Runs: command, seed, commit, simulator and package
versions, and the log lines. Anything not checked is labelled `Unverified:` with the check that
would settle it.

## Reproduce

The smallest failing case as a command with its seed. If it has not been shown in simulation yet,
say so and name the run that would show it.

## Impact

What it hides or breaks: which checks, which VPLAN rows, which mutant classes in the kill table.

## Resolution

Workaround or decision in this repository. For a DUT or vendor bug: how this repository's own
testbench handles it, and whether an upstream issue is worth filing.

## Cross-references

SPEC_ISSUES, TOOL_GAPS and VPLAN rows, related bugs, mutant IDs.

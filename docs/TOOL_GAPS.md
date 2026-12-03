# Tool gaps

One row per construct that the pinned tools do not support, or support differently. No check is dropped to get a pass; each row names its workaround.

| # | Construct | Tool and version | Error or behaviour | Workaround |
|---|---|---|---|---|
| 1 | `get_coverage()` on a coverpoint or cross | Verilator 5.054 | `%Error-UNSUPPORTED: Unsupported: 'get_coverage' of coverpoint or cross` | Covergroup-level `get_coverage()` works; per-coverpoint and per-cross numbers are computed from coverage.dat by script |
| 2 | `ignore_bins` in coverage.dat | Verilator 5.054 | Ignored bins are still written with hit counts, tagged `Bt=ignore` | Coverage script drops records tagged `Bt=ignore` (and illegal bins) |
| 3 | UVM DPI on Verilator | antmicro/uvm-verilator master 795b5f2 (1800.2-2017 1.0), Verilator 5.054 | `uvm_hdl.c:33: #error "hdl vendor backend is missing"`; builds only with `UVM_NO_DPI` | Use github.com/verilator/uvm 656f20d (1800.2-2020 3.1), whose DPI has a Verilator backend |
| 4 | Register map endianness | PeakRDL-uvm 2.4.0 with UVM 2020.3.1 (verilator/uvm 656f20d) | Generator emits `create_map(..., UVM_NO_ENDIAN)`; UVM raises `UVM/REG/MAPNOENDIANESS` (uvm_reg_map.svh:1442) on every address lookup and addresses read as 0 | Set `littleendian = true;` on the SystemRDL addrmap; generator then emits `UVM_LITTLE_ENDIAN`. Generated code is never edited |
| 5 | `std::randomize(v) with {...}` that fails | Verilator 5.054, Z3 5.3.3 | Returns 0 but still overwrites `v` with a value that breaks the constraint (unsatisfiable `with`: `v` 5 -> 79; solver unreachable: `v` 5 -> 24). Class `obj.randomize()` in the same cases returns 0 and keeps its previous values | Testbench uses class `randomize()` only, never `std::randomize()`; every `randomize()` return value is checked and a 0 is fatal |

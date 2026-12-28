#!/usr/bin/env python3
"""reach.py [--set DIR ...] --vendor TEST:SEEDS ... [--json PATH]: which mutants the vendor stimulus reaches.

A testbench can only kill a mutant that changes something it could see. The vendor suite runs once on the
unmodified design while the inputs of EF_SPI_APB are recorded. The recording is then replayed into every
mutant. A mutant is reached when an output differs in at least one run: IRQ, an SPI pin, or the data of an
APB read. Values that are unknown in the recording do not count. Up to the first difference the vendor
testbench would have sent exactly the same inputs. Reached is not wrong: the changed output may still be one
the specification allows.

The replay on the unmodified design has to give the recorded outputs, or nothing is written.
"""
import argparse
import concurrent.futures
import itertools
import os
import pathlib
import shutil
import subprocess
import sys

import mutate
import results

REPLAY = results.ROOT / "scripts/reach_replay.sv"
WRAPPER = "dut/EF_SPI/hdl/rtl/bus_wrappers/EF_SPI_APB.v"
RECORD = """
  integer rec_in, rec_out;                                // added by scripts/reach.py, scratch copy only
  wire [31:0] rec_read = PSEL & PENABLE & ~PWRITE & ~PCLK ? PRDATA : 0;
  initial begin rec_in = $fopen("inputs.txt", "w"); rec_out = $fopen("outputs.txt", "w"); end
  always @(PCLK, PRESETn, PSEL, PENABLE, PWRITE, PADDR, PWDATA, miso) begin
    $fdisplay(rec_in, "%0t %b", $realtime, {PCLK, PRESETn, PSEL, PENABLE, PWRITE, PADDR, PWDATA, miso});
    $fstrobe(rec_out, "%0t %b %b %b %b %h", $realtime, IRQ, mosi, csb, sclk, rec_read);
  end
endmodule
"""


def record(specs, jobs):
    """Folder of the vendor runs, each with inputs.txt and outputs.txt."""
    work = mutate.prepare({"id": "reach", "patch": None})
    wrapper = work / WRAPPER
    body, _, rest = wrapper.read_text().rpartition("endmodule")
    wrapper.write_text(body + RECORD + rest)
    if failed := [r for r in mutate.run_vendor(work, specs, jobs, 1800) if not r["passed"]]:
        sys.exit(f"reach.py: the vendor testbench fails on the unmodified design: {failed}")
    runs = sorted(p.parent for p in (work / "vendor/sim").glob("*/inputs.txt"))
    if len(runs) != len(list(mutate.regress.parse_specs(specs))):
        sys.exit(f"reach.py: {len(runs)} recordings, not one per run")
    return runs


def build(mutant):
    """Compile the replay bench on one design."""
    work = mutate.prepare({**mutant, "id": f"reach-{mutant['id']}"})
    files = [work / name for name in mutate.dut_files()]
    subprocess.run(["iverilog", "-g2012", "-DCLKG_GENERIC", "-s", "reach_replay", "-o", work / "replay.vvp",
                    *files, REPLAY], check=True, capture_output=True)
    return work


def visible(want, got):
    """Is there a difference where the recorded value is known? Before the reset it is x, and x shows nothing."""
    return any(a != b and any(p != q and p not in "xXzZ" for p, q in zip(a, b))
               for a, b in itertools.zip_longest(want.splitlines(), got.splitlines(), fillvalue=""))


def differs(work, run):
    """(any difference, a visible one) between the outputs of this design and the recorded ones."""
    out = work / f"{run.name}.txt"
    subprocess.run(["vvp", "-n", work / "replay.vvp", f"+IN={run / 'inputs.txt'}", f"+OUT={out}"],
                   check=True, capture_output=True)
    want, got = (run / "outputs.txt").read_text(), out.read_text()
    out.unlink()
    return want != got, visible(want, got)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--set", nargs="+", default=["mutants"], metavar="DIR", help="folders of the sets, default mutants")
    ap.add_argument("--vendor", nargs="+", required=True, metavar="TEST:SEEDS")
    ap.add_argument("--jobs", type=int, default=os.cpu_count(), help="parallel simulations")
    ap.add_argument("--json", type=pathlib.Path, default=mutate.WORK / "reach.json")
    args = ap.parse_args()
    if results.ROOT / "results" in args.json.resolve().parents and (changed := results.dirty()):
        sys.exit(f"reach.py: commit first: {' '.join(changed)}")      # fail now, not at the end
    mutants = []
    for folder in args.set:
        mutate.use_set(folder)
        mutants += mutate.check()

    runs = record(args.vendor, args.jobs)
    works = [build(m) for m in [{"id": "baseline", "patch": None}, *mutants]]
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        base, *found = [list(pool.map(differs, [w] * len(runs), runs)) for w in works]
    if wrong := sum(different for different, _ in base):          # exact, unknown values included
        sys.exit(f"reach.py: the replay does not reproduce {wrong} of {len(runs)} recordings")
    rows = [{"id": m["id"], "changed": sum(v for _, v in row), "runs": len(runs)}
            for m, row in zip(mutants, found)]
    for r in rows:
        print(f"{r['id']:<8} {'reached    ' if r['changed'] else 'not reached'} {r['changed']}/{r['runs']}")
    results.write(args.json, {"suite": args.vendor, "mutants": rows})
    for work in [*works, mutate.WORK / "reach"]:
        shutil.rmtree(work)
    print(f"reach: {sum(r['changed'] > 0 for r in rows)} of {len(rows)} mutants reached ({args.json})")


if __name__ == "__main__":
    main()

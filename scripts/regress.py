#!/usr/bin/env python3
"""regress.py [options] TEST:SEEDS ...: run UVM tests in parallel and judge every log.

  regress.py hello_test:1 random_test:1-20 --json results/regress.json

SEEDS is a number or a range. A run passes when the simulator exits 0, the UVM report summary is
there, it counts no UVM_ERROR and no UVM_FATAL, and no assertion failed. Everything else names the
check that fired.
"""
import argparse
import collections
import concurrent.futures
import os
import pathlib
import re
import subprocess
import sys
import time

import results

ROOT = pathlib.Path(__file__).resolve().parent.parent
MESSAGE = re.compile(r"^UVM_(ERROR|FATAL) (?!:).*?\[([^\]]+)\]", re.M)          # one report line
SUMMARY = re.compile(r"^UVM_(ERROR|FATAL) :\s*(\d+)$", re.M)                   # report summary
ASSERTION = re.compile(r"Assertion failed in \S*?(\w+): ", re.M)


def judge(log, rc):
    """(passed, {check: hits}) for one simulation log."""
    checks = collections.Counter(m[1] for m in MESSAGE.findall(log))
    checks.update(ASSERTION.findall(log))
    counts = {kind: int(n) for kind, n in SUMMARY.findall(log)}
    if rc == 0 and counts == {"ERROR": 0, "FATAL": 0} and not ASSERTION.search(log):
        return True, {}
    if not checks:                            # crashed or hung without a report
        checks["TIMEOUT" if rc is None else f"EXIT_{rc}"] = 1
    return False, dict(checks)


def run(binary, test, seed, logdir, timeout=300, coverage=False, extra=()):
    """Run one test with one seed; the log stays in logdir."""
    log = logdir / f"{test}_s{seed}.log"
    cmd = [str(binary), f"+UVM_TESTNAME={test}", f"+verilator+seed+{seed}",
           "+verilator+rand+reset+2", *extra]  # random power-up values: missing resets show
    if coverage:
        cmd.append(f"+verilator+coverage+file+{logdir / f'{test}_s{seed}.dat'}")
    start = time.monotonic()
    with open(log, "w") as f:
        try:
            rc = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, timeout=timeout).returncode
        except subprocess.TimeoutExpired:
            rc = None
    passed, checks = judge(log.read_text(errors="replace"), rc)
    return {"test": test, "seed": seed, "passed": passed, "checks": checks,
            "seconds": round(time.monotonic() - start, 2), "log": str(log)}


def parse_specs(specs):
    """'random_test:1-20' -> [('random_test', 1), ...]"""
    for spec in specs:
        test, _, seeds = spec.partition(":")
        first, _, last = (seeds or "1").partition("-")
        if int(last or first) < int(first):   # no run is not a pass
            sys.exit(f"regress.py: {spec} selects no seed")
        for seed in range(int(first), int(last or first) + 1):
            yield test, seed


def run_all(binary, specs, logdir, jobs, **kwargs):
    logdir.mkdir(parents=True, exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        futures = [pool.submit(run, binary, t, s, logdir, **kwargs) for t, s in parse_specs(specs)]
        for future in futures:
            yield future.result()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("specs", nargs="+", metavar="TEST:SEEDS")
    ap.add_argument("--bin", type=pathlib.Path, default=ROOT / "build/sim/sim")
    ap.add_argument("--logdir", type=pathlib.Path, default=ROOT / "build/logs")
    ap.add_argument("--jobs", type=int, default=os.cpu_count())
    ap.add_argument("--json", type=pathlib.Path, help="write the results here")
    ap.add_argument("--coverage", action="store_true", help="keep one coverage file per run")
    ap.add_argument("--show", action="store_true", help="print each log")
    ap.add_argument("--arg", action="append", default=[], help="extra simulator argument")
    args = ap.parse_args()

    runs = []
    for r in run_all(args.bin, args.specs, args.logdir, args.jobs,
                     coverage=args.coverage, extra=args.arg):
        if args.show:
            print(pathlib.Path(r["log"]).read_text(errors="replace"))
        fired = " ".join(f"{k}x{n}" for k, n in r["checks"].items())
        print(f"{'PASS' if r['passed'] else 'FAIL'} {r['test']:<22} seed {r['seed']:<4} "
              f"{r['seconds']:6.1f} s  {fired or r['log']}")
        runs.append(r)
    failed = sum(not r["passed"] for r in runs)
    print(f"regress: {len(runs)} runs, {failed} failed")
    if args.json:
        for r in runs:                        # a path on this machine says nothing in a result
            r["log"] = pathlib.Path(r["log"]).name
        results.write(args.json, {"runs": runs})
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

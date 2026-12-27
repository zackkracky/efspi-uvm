#!/usr/bin/env python3
"""mutate.py [options]: run both testbenches on the frozen mutants and write the kill table.

  mutate.py --freeze                 write mutants/MANIFEST.sha256, once, before any testbench runs
  mutate.py --check                  hashes match, no file missing or extra, patches apply and compile
  mutate.py --set mutants/set2 ...    the same for another frozen set
  mutate.py --own random_test:1-10 --vendor spi_pr_test:1-6 --json results/killtable.json

A run needs a clean --check and a committed manifest. The unmodified design goes first and has to
pass everything. A mutant is killed when at least one run on it fails; one that does not build is
an error, not a kill.
"""
import argparse
import collections
import concurrent.futures
import hashlib
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import time

import regress
import results

ROOT = pathlib.Path(__file__).resolve().parent.parent
MUTANTS = ROOT / "mutants"
MANIFEST = MUTANTS / "MANIFEST.sha256"
WORK = ROOT / "build/mut"
VENDOR = ROOT / "vendor_tb/work"
HEADER = re.compile(r"^# (id|class|file|description): (.+)$", re.M)
VERDICT = re.compile(r"^vendor-tb: .* (PASS|FAIL|UNKNOWN) \(vvp rc=.*, log (.+)\)$", re.M)
# Where dut/ files sit in the vendor clone; both trees hold the commits listed in dut/UPSTREAM.md
CLONE_DIRS = {"dut/EF_SPI/": "EF_SPI/", "dut/EF_IP_UTIL/": "EF_SPI/ip/EF_IP_UTIL/"}


def use_set(folder):
    """Work on another set: a folder with its own patches and its own manifest."""
    global MUTANTS, MANIFEST
    MUTANTS = (ROOT / folder).resolve()
    MANIFEST = MUTANTS / "MANIFEST.sha256"


def load():
    """[{id, class, file, description, patch}] for every patch of the set."""
    mutants = [{**dict(HEADER.findall(p.read_text())), "patch": p} for p in sorted(MUTANTS.glob("*.patch"))]
    for m in mutants:
        if not m["patch"].name.startswith(m.get("id", "?") + "-") or len(m) != 5:
            sys.exit(f"mutate.py: bad header in {m['patch'].name}")
    return mutants


def hashes():
    """Manifest text for the patches as they are now, paths from the repository root."""
    return "".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.relative_to(ROOT)}\n"
                   for p in sorted(MUTANTS.glob("*.patch")))


def committed_manifest():
    """The manifest in HEAD, or None."""
    r = subprocess.run(["git", "show", f"HEAD:./{MANIFEST.relative_to(ROOT)}"], cwd=ROOT,
                       capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def freeze():
    if committed_manifest() is not None:      # a surviving mutant is a result, not a reason to edit
        sys.exit("mutate.py: the manifest is committed, the mutants are frozen")
    mutants = load()
    MANIFEST.write_text(hashes())
    print(f"mutate.py: froze {len(mutants)} mutants in {MANIFEST.relative_to(ROOT)}")


def make(*args):
    r = subprocess.run(["make", "-s", *args], cwd=ROOT, capture_output=True, text=True)
    if r.returncode:
        sys.exit(f"mutate.py: make {' '.join(args)} failed\n{r.stdout}{r.stderr}")


def prepare(mutant):
    """Copy dut/ to build/mut/<id>/, apply the patch, write the file list for DUT_F."""
    work = WORK / mutant["id"]
    shutil.rmtree(work, ignore_errors=True)
    shutil.copytree(ROOT / "dut", work / "dut")
    if mutant["patch"]:
        with open(mutant["patch"]) as f:
            r = subprocess.run(["patch", "-p1", "--fuzz=0", "-d", work], stdin=f, capture_output=True, text=True)
        if r.returncode or "offset" in r.stdout:
            sys.exit(f"mutate.py: {mutant['patch'].name} does not apply cleanly\n{r.stdout}{r.stderr}")
    rel = work.relative_to(ROOT)
    (work / "rtl.f").write_text("".join(f"{rel}/{line}\n" for line in dut_files()))
    return work


def dut_files():
    return (ROOT / "dut/rtl.f").read_text().split()


def check():
    """Exit with the reason when the mutants are not exactly the frozen, working set."""
    if not MANIFEST.exists():
        sys.exit("mutate.py: no manifest, run --freeze first")
    frozen, now = (dict(reversed(line.split("  ")) for line in text.splitlines())
                   for text in (MANIFEST.read_text(), hashes()))
    bad = [f"{name}: {'extra' if name not in frozen else 'missing' if name not in now else 'changed'}"
           for name in sorted(frozen.keys() | now.keys()) if frozen.get(name) != now.get(name)]
    if bad:
        sys.exit(f"mutate.py: {MUTANTS.relative_to(ROOT)} differs from the manifest\n  " + "\n  ".join(bad))
    mutants = load()
    for m in mutants:
        rel = prepare(m).relative_to(ROOT)
        make("lint-dut", f"BUILD={rel}", f"DUT_F={rel}/rtl.f")
    print(f"mutate.py: {len(mutants)} mutants match the manifest, apply and compile")
    return mutants


def run_own(work, specs, jobs, timeout):
    """Build this project's testbench on the design in work and run the suite."""
    rel = work.relative_to(ROOT)
    make("-B", "build", f"SIM_DIR={rel}/sim", f"DUT_F={rel}/rtl.f")
    runs = list(regress.run_all(work / "sim/sim", specs, work / "logs", jobs, timeout=timeout))
    shutil.rmtree(work / "sim")               # close to 1 GB each
    return runs


def run_vendor(work, specs, jobs, timeout):
    """Put the design in a scratch copy of the vendor clone and run the vendor suite there."""
    scratch = work / "vendor"
    shutil.copytree(VENDOR / "EF_SPI", scratch / "EF_SPI")
    for name in dut_files():
        prefix = next(p for p in CLONE_DIRS if name.startswith(p))
        target = scratch / (CLONE_DIRS[prefix] + name.removeprefix(prefix))
        if target.read_bytes() != (ROOT / name).read_bytes():
            sys.exit(f"mutate.py: {name} is not the file in the vendor clone")
        shutil.copy(work / name, target)
    first, *rest = regress.parse_specs(specs)
    runs = [vendor_run(scratch, *first, timeout)]                 # also builds sim.vvp for the others
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        runs += pool.map(lambda spec: vendor_run(scratch, *spec, timeout), rest)
    return runs


def vendor_run(scratch, test, seed, timeout):
    env = {**os.environ, "VTB_WORK": str(scratch), "VTB_VENV": str(VENDOR / "venv"),
           "IVERILOG_DUMPER": "none"}          # no waveforms
    start = time.monotonic()
    p = subprocess.Popen(["make", "-s", "vendor-tb", f"TEST={test}", f"SEED={seed}"], cwd=ROOT, env=env,
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, start_new_session=True)
    try:
        output, _ = p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)      # make, run.sh and vvp
        p.communicate()
        checks = {"TIMEOUT": 1}
    else:
        m = VERDICT.search(output)
        if not m:
            sys.exit(f"mutate.py: vendor testbench did not run {test} seed {seed}\n{output}")
        checks = {} if m[1] == "PASS" else vendor_checks(pathlib.Path(m[2]).read_text(errors="replace"), test, m[1])
    return {"test": test, "seed": seed, "passed": not checks, "checks": checks,
            "seconds": round(time.monotonic() - start, 2)}


def vendor_checks(log, test, verdict):
    """Message IDs of the errors; the closing fatals (test name, FOUND ERRORS) only repeat them."""
    checks = collections.Counter(m[1] for m in regress.MESSAGE.findall(log))
    return {k: n for k, n in checks.items() if k not in (test, "FOUND ERRORS")} or {verdict: 1}


def summary(runs):
    checks = collections.Counter()
    for r in runs:
        checks.update(r["checks"])
    failed = sum(not r["passed"] for r in runs)
    return {"killed": failed > 0, "checks": dict(checks), "failed": failed, "runs": len(runs)}


def run_table(mutants, suites, jobs):
    """Baseline, then every mutant, on both testbenches."""
    runners = {"own": run_own, "vendor": run_vendor}
    limits = {}
    work = prepare({"id": "baseline", "patch": None})
    for name, specs in suites.items():
        runs = runners[name](work, specs, jobs, 1800)
        slowest = max(r["seconds"] for r in runs)
        if failed := [f"{r['test']}:{r['seed']} {r['checks']}" for r in runs if not r["passed"]]:
            sys.exit(f"mutate.py: {name} baseline fails, nothing can be concluded\n  " + "\n  ".join(failed))
        limits[name] = max(60, 5 * slowest)   # a run past this hangs, and that is a kill
        print(f"baseline {name:<7} {len(runs)} runs pass, slowest {slowest:.0f} s", flush=True)
    rows = []
    for m in mutants:
        row = {k: m[k] for k in ("id", "class", "file", "description")}
        work = prepare(m)
        for name, specs in suites.items():
            row[name] = s = summary(runners[name](work, specs, jobs, limits[name]))
            fired = " ".join(f"{k}x{n}" for k, n in s["checks"].items())
            print(f"{m['id']:<8} {name:<7} {'killed  ' if s['killed'] else 'survived'} "
                  f"{s['failed']}/{s['runs']}  {fired}", flush=True)
        rows.append(row)
    return rows


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--set", default="mutants", metavar="DIR", help="folder of the set, default mutants")
    ap.add_argument("--freeze", action="store_true")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--own", nargs="+", metavar="TEST:SEEDS", help="suite for this project's testbench")
    ap.add_argument("--vendor", nargs="+", metavar="TEST:SEEDS", help="suite for the vendor testbench")
    ap.add_argument("--only", metavar="ID", help="one mutant; the baseline still runs")
    ap.add_argument("--jobs", type=int, default=os.cpu_count(), help="parallel simulations")
    ap.add_argument("--json", type=pathlib.Path, default=WORK / "killtable.json")
    args = ap.parse_args()
    use_set(args.set)
    if args.freeze:
        return freeze()
    if args.check:
        check()
        return 0

    suites = {name: specs for name, specs in (("own", args.own), ("vendor", args.vendor)) if specs}
    if not suites:
        ap.error("give --own and --vendor, or one of them")
    if ROOT / "results" in args.json.resolve().parents:           # fail now, not after an hour
        if args.only or len(suites) < 2:
            ap.error("a partial table does not go to results/")
        if changed := results.dirty():
            sys.exit(f"mutate.py: commit first: {' '.join(changed)}")
    mutants = check()
    if committed_manifest() != MANIFEST.read_text():
        sys.exit(f"mutate.py: commit {MANIFEST.relative_to(ROOT)} before any testbench sees a mutant")
    if args.only:
        mutants = [m for m in mutants if m["id"] == args.only] or ap.error(f"no mutant {args.only}")
    rows = run_table(mutants, suites, args.jobs)
    results.write(args.json, {"suites": suites, "mutants": rows})
    killed = ", ".join(f"{name} {sum(r[name]['killed'] for r in rows)}/{len(rows)}" for name in suites)
    print(f"killtable: {killed} killed ({args.json})")


if __name__ == "__main__":
    sys.exit(main())

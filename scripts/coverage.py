#!/usr/bin/env python3
"""coverage.py [FILE|GLOB ...] [--json PATH]: merge coverage data and report it per VPLAN row.

  coverage.py                                              # build/logs/*.dat, left by regress.py --coverage
  coverage.py 'build/logs/random_test_*.dat' --json results/coverage.json

Functional: a bin is hit with a count of 1 or more, summed over all files. Bins tagged as ignored or
illegal do not count. Percentages are hit bins over all bins, without weights.
Code, dut/ only:
  line    source lines holding a line-coverage block; hit when every block on the line has run
  branch  branch directions (if, else, case item, both sides of ?:)
  toggle  signal bits, each direction a point of its own
"""
import argparse
import collections
import glob
import pathlib
import re
import sys

import results

# VPLAN row: the points that measure it. Every point has to be in a row.
VPLAN = {
    "REG-01": [],
    "REG-02": ["reg.read", "reg.write"],
    "REG-03": ["frame.pr"],
    "REG-04": ["ctrl.gclk"],
    "REG-05": ["unmapped.write"],
    "RST-01": ["reset.on_pins", "reset.tx_held", "reset.rx_held", "reset.flag_enabled"],
    "SPI-01": ["frame.mode", "frame.mosi", "frame.mode_x_mosi"],
    "SPI-02": ["frame.mode", "frame.miso", "frame.mode_x_miso", "frame.rx_en"],
    "SPI-03": ["ctrl.ss", "ctrl.enable"],
    "FIFO-01": ["fifo.mode", "fifo.tx", "fifo.rx", "fifo.mode_x_tx", "fifo.mode_x_rx"],
    "FIFO-02": ["fifo.tx", "fifo.rx", "fifo.tx_threshold", "fifo.rx_threshold"],
    "FIFO-03": ["reg.flush"],
    "IRQ-01": ["irq.ris_set", "irq.ris_clear", "irq.mis_unmasked", "irq.mis_masked", "irq_line.irq"],
    "IRQ-02": ["irq.ic"],
}
# Rows that are not decided by coverage: status and reason.
DECIDED = {
    "REG-01": ("waived", "no bins: reg_reset_test compares every reset value and has to pass"),
}

KINDS = ("line", "branch", "toggle")
RECORD = re.compile(r"^C '(.*)' (\d+)$")
VPLAN_ID = re.compile(r"^\| ([A-Z]+-\d+) \|", re.M)


def read(paths):
    """[(fields, count)] of every record; equal records of different files are summed."""
    counts = collections.Counter()
    for path in paths:
        for line in pathlib.Path(path).read_text().splitlines():
            if m := RECORD.match(line):
                counts[m[1]] += int(m[2])
    return [(dict(f.split("\2", 1) for f in key.split("\1")[1:]), n) for key, n in counts.items()]


def tally(hit, total, total_name="total"):
    return {"hit": hit, total_name: total, "pct": round(100 * hit / total, 2) if total else 0.0}


def functional(records):
    """{group: {point: {bin: count}}} from the covergroup records."""
    groups = collections.defaultdict(lambda: collections.defaultdict(collections.Counter))
    for f, n in records:
        if f["t"] != "covergroup" or "Bt" in f:           # Bt=ignore, Bt=illegal: not a goal
            continue
        name = f["page"].split("/", 1)[1]                 # h is <name>.<point>.<bin>
        point = f["h"][len(name) + 1:-len(f["B"]) - 1]
        label = re.sub(r"auto(?:_(\d+)|\[(\w+)\])", r"\1\2", f["B"].strip("<>"))    # auto_0, auto[TXE]
        groups[name.split("::")[-1].removeprefix("cg_")][point][label] += n
    return groups


def functional_report(groups):
    out = []
    for group, points in sorted(groups.items()):
        rows = [{"name": point, "hit": sum(n > 0 for n in bins.values()), "bins": len(bins),
                 "missing": sorted(b for b, n in bins.items() if not n)}
                for point, bins in sorted(points.items())]
        out.append({"name": group, "hit": sum(r["hit"] for r in rows),
                    "bins": sum(r["bins"] for r in rows), "points": rows})
    return {**tally(sum(g["hit"] for g in out), sum(g["bins"] for g in out), "bins"), "groups": out}


def covered_lines(f):
    """Source lines of one point: its own and the ranges in S, such as 12-14,17."""
    lines = {int(f["l"])}
    for part in filter(None, f.get("S", "").split(",")):
        first, _, last = part.partition("-")
        lines.update(range(int(first), int(last or first) + 1))
    return lines


def code_report(records):
    files = collections.defaultdict(lambda: {kind: collections.defaultdict(list) for kind in KINDS})
    for i, (f, n) in enumerate(records):
        if f["t"] in KINDS and f["f"].startswith("dut/"):
            for item in covered_lines(f) if f["t"] == "line" else [i]:
                files[f["f"]][f["t"]][item].append(n)
    per_file = {name: {kind: tally(sum(min(c) > 0 for c in items.values()), len(items))
                       for kind, items in kinds.items()} for name, kinds in sorted(files.items())}
    total = {kind: tally(*(sum(t[kind][key] for t in per_file.values()) for key in ("hit", "total")))
             for kind in KINDS}
    return {**total, "files": per_file}


def vplan_report(func):
    points = {f"{g['name']}.{p['name']}": p for g in func["groups"] for p in g["points"]}
    mapped = {item for items in VPLAN.values() for item in items}
    if points.keys() != mapped:
        sys.exit(f"coverage.py: VPLAN table and data differ: {' '.join(sorted(points.keys() ^ mapped))}")
    ids = set(VPLAN_ID.findall((results.ROOT / "docs/VPLAN.md").read_text()))
    if ids != VPLAN.keys():
        sys.exit(f"coverage.py: VPLAN table and docs/VPLAN.md differ: {' '.join(sorted(ids ^ VPLAN.keys()))}")
    rows = []
    for row, items in VPLAN.items():
        hit = sum(points[i]["hit"] for i in items)
        bins = sum(points[i]["bins"] for i in items)
        status, reason = DECIDED.get(row) or (
            ("covered", "") if hit == bins else ("open", f"{bins - hit} of {bins} bins not hit"))
        rows.append({"id": row, "items": items, "hit": hit, "bins": bins, "status": status,
                     "reason": reason})
    return rows


def show(report):
    func, code = report["functional"], report["code"]
    print(f"functional: {func['hit']}/{func['bins']} bins, {func['pct']} %")
    for group in func["groups"]:
        for p in group["points"]:
            more = f" and {len(p['missing']) - 4} more" if len(p["missing"]) > 4 else ""
            missing = f"  missing {' '.join(p['missing'][:4])}{more}" if p["missing"] else ""
            print(f"  {group['name'] + '.' + p['name']:<20} {p['hit']:>3}/{p['bins']}{missing}")
    print("code, dut/ only:" + "".join(f"{kind:>20}" for kind in KINDS))
    for name, kinds in [*code["files"].items(), ("total", code)]:
        cells = (f"{kinds[k]['hit']}/{kinds[k]['total']} {kinds[k]['pct']:6.2f} %"
                 if kinds[k]["total"] else "none" for k in KINDS)
        print(f"  {pathlib.Path(name).name:<14}" + "".join(f"{cell:>20}" for cell in cells))
    print("vplan:")
    for row in report["vplan"]:
        line = f"  {row['id']:<8} {row['status']:<8} {row['hit']:>3}/{row['bins']:<3} {row['reason']}"
        print(line.rstrip())


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("files", nargs="*", metavar="FILE|GLOB",
                    default=[str(results.ROOT / "build/logs/*.dat")])
    ap.add_argument("--json", type=pathlib.Path, help="write the report here")
    args = ap.parse_args()

    paths = sorted({path for pattern in args.files for path in glob.glob(pattern)})
    if not paths:
        sys.exit(f"coverage.py: no coverage data: {' '.join(args.files)}")
    records = read(paths)
    func = functional_report(functional(records))
    report = {"functional": func, "code": code_report(records), "vplan": vplan_report(func)}
    print(f"coverage: {len(paths)} files")
    show(report)
    if args.json:
        results.write(args.json, report)


if __name__ == "__main__":
    main()

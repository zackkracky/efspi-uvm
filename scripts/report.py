#!/usr/bin/env python3
"""report.py [--check] [--results DIR] [FILE ...]: fill the result blocks of README.md and docs/REPORT.md.

A block is <!-- results:NAME --> ... <!-- /results -->; NAME is summary, regression, coverage,
killtable, killtable2 or versions. Every number comes from the JSON files in results/; killtable2 is
the second mutant set, measured after the checks were extended. reach.json says which mutants change an
output under the vendor stimulus.
--check changes nothing and exits 1 when a block is stale.
"""
import argparse
import collections
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
BLOCK = re.compile(r"(<!-- results:(\w+) -->\n)(.*?)(<!-- /results -->)", re.S)
KINDS = ("line", "branch", "toggle")
EXPECTS_BUG = "bug"                                     # bugNN_test passes while its documented bug still shows
KILLS = {"killtable": "first set", "killtable2": "second set"}
SUITES = {"own": "This testbench", "vendor": "Vendor testbench"}
OUTCOMES = {"both": "both testbenches", "own": "this testbench only",
            "vendor": "the vendor testbench only", "neither": "neither"}


# Data shared with site.py

def load(results):
    """{"regress": ..., "coverage": ..., "killtable": ..., ...}; None for a file that does not exist."""
    paths = {name: results / f"{name}.json" for name in ("regress", "coverage", *KILLS, "reach")}
    return {name: json.loads(p.read_text()) if p.exists() else None for name, p in paths.items()}


def not_run(name):
    return f"Not run yet: results/{name}.json does not exist."


def pct(hit, total):
    """Rounded down, so 100.0 % always means every one."""
    return f"{1000 * hit // total / 10:.1f} %" if total else "n/a"


def share(count, total="total"):
    """[hit of total, percentage] of one coverage entry; bins are counted as "bins", code as "total"."""
    return [f"{count['hit']} of {count[total]}", pct(count["hit"], count[total])]


def split_row(line):
    """Cells of one Markdown table line."""
    return [c.strip() for c in re.split(r"(?<!\\)\|", line.strip().strip("|"))]


def vplan(path=ROOT / "docs/VPLAN.md"):
    """{row id: feature}, in plan order."""
    rows = [split_row(line) for line in path.read_text().splitlines() if line.startswith("|")]
    return {r[0]: r[1] for r in rows if re.fullmatch(r"[A-Z]+-\d+", r[0])}


def coverage_rows(coverage):
    """[(id, feature, entry)] for every plan row; entry is None when the file does not know the row."""
    measured = {row["id"]: row for row in coverage["vplan"]}
    features = vplan()
    features.update((i, "") for i in measured if i not in features)
    return [(i, feature, measured.get(i)) for i, feature in features.items()]


def by_test(runs):
    """{test: {"runs", "failed": [seed], "checks": Counter, "seconds"}}"""
    tests = {}
    for r in runs:
        empty = {"runs": 0, "failed": [], "checks": collections.Counter(), "seconds": 0}
        t = tests.setdefault(r["test"], empty)
        t["runs"] += 1
        t["seconds"] += r["seconds"]
        t["checks"].update(r["checks"])
        if not r["passed"]:
            t["failed"].append(r["seed"])
    return tests


def killed(mutants, suite):
    """(killed, mutants this suite ran on)"""
    ran = [m[suite]["killed"] for m in mutants if m.get(suite)]
    return sum(ran), len(ran)


def outcomes(mutants):
    """{outcome: [mutant id]} over the mutants both testbenches ran on."""
    groups = {name: [] for name in OUTCOMES}
    for m in mutants:
        if m.get("own") and m.get("vendor"):
            name = {(True, True): "both", (True, False): "own", (False, True): "vendor",
                    (False, False): "neither"}[m["own"]["killed"], m["vendor"]["killed"]]
            groups[name].append(m["id"])
    return groups


def reached(data, kind):
    """The mutants of one set that change an output under the vendor stimulus, or None when not measured."""
    if not data[kind] or not data["reach"]:
        return None
    changed = {m["id"]: m["changed"] for m in data["reach"]["mutants"]}
    return [m for m in data[kind]["mutants"] if changed[m["id"]]]


def expects_bug(runs):
    """How many runs pass only while a documented design bug still shows."""
    return sum(r["test"].startswith(EXPECTS_BUG) for r in runs)


def tools(data):
    """{tool: [version, ...]} over all files; more than one version means the files disagree."""
    versions = collections.defaultdict(list)
    for payload in filter(None, data.values()):
        for name, version in payload["meta"]["tools"].items():
            if version not in versions[name]:
                versions[name].append(version)
    return versions


def commits(data):
    return {payload["meta"]["commit"] for payload in data.values() if payload}


# Markdown

def text(value):
    return str(value).replace("<", "&lt;").replace("|", "\\|").replace("\n", " ")


def code(value):
    return "`" + str(value).replace("`", "'").replace("|", "\\|").replace("\n", " ") + "`"


def table(header, rows):
    return ["| " + " | ".join(r) + " |" for r in [header, ["---"] * len(header), *rows]]


def fired(checks):
    return ", ".join(code(c) for c, _ in collections.Counter(checks).most_common()) or "-"


def summary(data):
    regress, coverage = data["regress"], data["coverage"]
    rows = []
    if regress:
        passed = sum(r["passed"] for r in regress["runs"])
        rows.append(["Regression", f"{passed} of {len(regress['runs'])} runs as expected, "
                                   f"{len(by_test(regress['runs']))} tests; {expects_bug(regress['runs'])} of the "
                                   "runs expect a documented design bug"])
    else:
        rows.append(["Regression", not_run("regress")])
    if coverage:
        bins, percent = share(coverage["functional"], "bins")
        status = collections.Counter(entry["status"] if entry else "not measured"
                                     for _, _, entry in coverage_rows(coverage))
        rows.append(["Functional coverage", f"{percent} ({bins} bins)"])
        rows.append(["Verification plan rows", ", ".join(f"{n} {s}" for s, n in status.items())])
        rows.append(["Code coverage", ", ".join(f"{k} {share(coverage['code'][k])[1]}" for k in KINDS)])
    else:
        rows.append(["Coverage", not_run("coverage")])
    for kind, which in KILLS.items():
        if not data[kind]:
            rows.append([f"Mutants killed, {which}", not_run(kind)])
            continue
        for suite, name in SUITES.items():
            hit, ran = killed(data[kind]["mutants"], suite)
            rows.append([f"Mutants killed, {which}, {name.lower()}", f"{hit} of {ran}" if ran else "not run yet"])
        if visible := reached(data, kind):
            rows.append([f"The same, {which}, only mutants the vendor stimulus reaches", ", ".join(
                f"{name.lower()} {' of '.join(map(str, killed(visible, suite)))}" for suite, name in SUITES.items())])
    return table(["Result", "Value"], rows)


def regression(data):
    if not data["regress"]:
        return [not_run("regress")]
    return table(["Test", "Runs", "Passed", "Failing seeds", "Checks that fired", "Seconds"],
                 [[code(name), str(t["runs"]), str(t["runs"] - len(t["failed"])),
                   ", ".join(map(str, t["failed"])) or "-", fired(t["checks"]), f"{t['seconds']:.1f}"]
                  for name, t in by_test(data["regress"]["runs"]).items()])


def coverage(data):
    if not data["coverage"]:
        return [not_run("coverage")]
    rows = []
    for i, feature, entry in coverage_rows(data["coverage"]):
        if entry:
            status = entry["status"] + (f": {text(entry['reason'])}" if entry["reason"] else "")
            rows.append([i, feature, *share(entry, "bins"), status])
        else:
            rows.append([i, feature, "-", "-", "not measured"])
    simulator = data["coverage"]["meta"]["tools"].get("verilator", "simulator not recorded")
    return [*table(["Plan row", "Feature", "Bins hit", "Coverage", "Status"], rows), "",
            *table([f"Code coverage ({text(simulator)})", "Hit", "Coverage"],
                   [[k.capitalize(), *share(data["coverage"]["code"][k])] for k in KINDS])]


def killtable(data, kind="killtable"):
    if not data[kind]:
        return [not_run(kind)]
    mutants, rows = data[kind]["mutants"], []
    for m in mutants:
        row = [text(m["id"]), text(m["class"])]
        for suite in SUITES:
            s = m.get(suite)
            row += [f"{'killed' if s['killed'] else 'survived'} ({s['failed']} of {s['runs']} runs)",
                    fired(s["checks"])] if s else ["not run", "-"]
        rows.append(row)
    lines = table(["Mutant", "Class", "This testbench", "Checks that fired",
                   "Vendor testbench", "Checks that fired"], rows)
    if any(outcomes(mutants).values()):
        lines += ["", *(f"- Killed by {OUTCOMES[k]}: {', '.join(map(text, ids)) or 'none'}"
                        for k, ids in outcomes(mutants).items())]
    if (visible := reached(data, kind)) is not None:
        hidden = [text(m["id"]) for m in mutants if m not in visible]
        lines.append(f"- Not reached by the vendor stimulus (no output changes in any vendor run): "
                     f"{', '.join(hidden) or 'none'}")
    return lines


def killtable2(data):
    return killtable(data, "killtable2")


def versions(data):
    if not any(data.values()):
        return ["Not run yet: results/ is empty."]
    lines = table(["File", "Command", "Commit", "Date"],
                  [[f"results/{name}.json", code(p["meta"]["command"]), code(p["meta"]["commit"][:12]),
                    p["meta"]["date"]] for name, p in data.items() if p])
    lines += ["", *table(["Tool", "Version"],
                         [[name, " / ".join(map(text, v))] for name, v in tools(data).items()])]
    if len(commits(data)) > 1:
        lines += ["", "The files above were measured at different commits."]
    return lines


BLOCKS = {f.__name__: f for f in (summary, regression, coverage, killtable, killtable2, versions)}


def fill(path, content, data):
    names = [name for _, name, _, _ in BLOCK.findall(content)]
    if unknown := sorted(set(names) - BLOCKS.keys()):
        sys.exit(f"report: {path}: unknown block {', '.join(unknown)}")
    if not names or not len(names) == content.count("<!-- results:") == content.count("<!-- /results -->"):
        sys.exit(f"report: {path}: no block, or a block that is not closed")
    return BLOCK.sub(lambda m: m[1] + "\n".join(BLOCKS[m[2]](data)) + "\n" + m[4], content)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("files", nargs="*", type=pathlib.Path,
                    default=[ROOT / "README.md", ROOT / "docs/REPORT.md"])
    ap.add_argument("--results", type=pathlib.Path, default=ROOT / "results")
    ap.add_argument("--check", action="store_true", help="only report stale blocks")
    args = ap.parse_args()

    data, stale = load(args.results), False
    for path in args.files:
        old = path.read_text()
        new = fill(path, old, data)
        if new != old and not args.check:
            path.write_text(new)
        stale |= new != old
        state = "up to date" if new == old else "stale, run make report" if args.check else "updated"
        print(f"report: {path.name} {state}")
    return 1 if stale and args.check else 0


if __name__ == "__main__":
    sys.exit(main())

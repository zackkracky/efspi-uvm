#!/usr/bin/env python3
"""site.py [--out DIR] [--results DIR]: build the static results site.

Numbers come from results/*.json, text from docs/VPLAN.md, BUG_LOG.md and SPEC_ISSUES.md.
Plain HTML and one style sheet: no script, no request to another host.
"""
import argparse
import html
import pathlib
import re

import report

ROOT = report.ROOT
REPO = "https://github.com/zackkracky/efspi-uvm"
PAGES = {"index.html": "Overview", "coverage.html": "Coverage", "mutants.html": "Kill table",
         "bugs.html": "Bugs and spec issues"}
MARKS = {"covered": "✓", "killed": "✓", "passed": "✓", "open": "○", "waived": "–", "not measured": "–",
         "not run": "–", "survived": "✗", "failed": "✗"}
CSS = """\
/* style.css: light and dark, one column on a phone */
:root {
  color-scheme: light dark;
  --page: #ffffff; --ink: #191919; --ink-2: #666666; --line: #e7e7e7; --axis: #c2c2c2;
  --link: #1757ac; --good: #0aac23; --bad: #dc3c3d; --fill: #257de0; --track: #cce3fd;
  --own: #257de0; --vendor: #f47230;
  --heading: Bahnschrift, "DIN Alternate", "Franklin Gothic Medium", "Arial Narrow", sans-serif;
}
@media (prefers-color-scheme: dark) {
  :root {
    --page: #191919; --ink: #efefef; --ink-2: #9c9c9c; --line: #303030; --axis: #474747;
    --link: #84b9f3; --fill: #338ced; --track: #0e3d7e; --own: #338ced; --vendor: #e76624;
  }
}
* { box-sizing: border-box; }
body { margin: 0; background: var(--page); color: var(--ink); font: 16px/1.55 system-ui, sans-serif; }
header, main, footer { max-width: 70rem; margin: 0 auto; padding: 0 1.25rem; }
header { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0 2rem; padding-top: 1rem; }
header p { margin: 0; font: 600 1.05rem var(--heading); }
nav ul { display: flex; flex-wrap: wrap; gap: 0 1.25rem; margin: 0; padding: 0; list-style: none; }
nav a { display: inline-block; padding: .4rem 0; }
nav a[aria-current] { color: var(--ink); text-decoration-thickness: 2px; }
a { color: var(--link); text-underline-offset: .2em; }
:focus-visible { outline: 2px solid var(--fill); outline-offset: 2px; }
h1, h2, h3 { font-family: var(--heading); font-weight: 600; line-height: 1.2; }
h1 { max-width: 24em; margin: 2.5rem 0 1rem; font-size: 2.1rem; }
h2 { margin: 3rem 0 .5rem; font-size: 1.45rem; }
h3 { margin: 2rem 0 .25rem; font-size: 1.1rem; }
main > p, main > ul { max-width: 68ch; }
code { font: .875em ui-monospace, Menlo, Consolas, monospace; overflow-wrap: anywhere; }
footer { margin-top: 4rem; padding-bottom: 2rem; color: var(--ink-2); font-size: .875rem; }
.scroll { overflow-x: auto; margin: 1rem 0; }
table { width: 100%; border-collapse: collapse; font-size: .92rem; }
caption { padding: .4rem 0; text-align: left; color: var(--ink-2); }
th, td { padding: .5rem 1.25rem .5rem 0; text-align: left; vertical-align: top; border-top: 1px solid var(--line); }
thead th { border-top: 0; color: var(--ink-2); font-weight: 400; white-space: nowrap; }
.num { text-align: right; font-variant-numeric: tabular-nums; white-space: nowrap; }
.meter { display: block; min-width: 7rem; height: 10px; margin-top: .45rem; border-radius: 0 4px 4px 0;
         background: var(--track); }
.meter i { display: block; height: 100%; border-radius: 0 4px 4px 0; background: var(--fill); }
.state { white-space: nowrap; }
.good b { color: var(--good); }
.bad b { color: var(--bad); }
.trace { display: block; font: 13px system-ui, sans-serif; }
.trace text { fill: var(--ink-2); }
.trace .name { fill: var(--ink); font-size: 14px; }
.trace .slot { stroke: var(--line); stroke-width: 1; }
.trace .hit { fill: transparent; }
.trace g:hover .hit { fill: var(--ink); fill-opacity: .07; }
.trace path { fill: none; stroke-width: 2; stroke-linejoin: round; }
.trace .own { stroke: var(--own); }
.trace .vendor { stroke: var(--vendor); }
.trace .none { stroke: var(--axis); }
@media (forced-colors: active) {
  .meter { border: 1px solid CanvasText; }
  .meter i { background: CanvasText; forced-color-adjust: none; }
  .trace path { stroke: CanvasText; }
  .trace text { fill: CanvasText; }
}
"""


# HTML pieces. esc() is applied where a value enters the page; everything else is markup already.

def esc(value):
    return html.escape(str(value))


def code(value):
    return f"<code>{esc(value)}</code>"


def table(caption, header, rows):
    """rows of HTML cells; the first cell names the row, a header ending in '#' is a number column."""
    numbers = [h.endswith("#") for h in header]
    css = [' class="num"' if n else "" for n in numbers]
    head = "".join(f'<th scope="col"{c}>{esc(h.rstrip("#"))}</th>' for h, c in zip(header, css))
    body = "".join("<tr>" + "".join(f'<th scope="row"{c}>{v}</th>' if i == 0 else f"<td{c}>{v}</td>"
                                    for i, (v, c) in enumerate(zip(row, css))) + "</tr>\n" for row in rows)
    return (f'<div class="scroll" role="region" aria-label="{esc(caption)}" tabindex="0"><table>\n'
            f"<caption>{esc(caption)}</caption>\n<thead><tr>{head}</tr></thead>\n"
            f"<tbody>\n{body}</tbody></table></div>\n")


def state(word):
    css = {"✓": " good", "✗": " bad"}.get(MARKS.get(word), "")
    return f'<span class="state{css}"><b aria-hidden="true">{MARKS.get(word, "")}</b> {esc(word)}</span>'


def meter(hit, total):
    """The figure stands in the next column, so the bar itself is hidden from screen readers."""
    width = 100 * hit / total if total else 0
    return f'<span class="meter" aria-hidden="true"><i style="width:{width:.1f}%"></i></span>'


def fired(checks):
    return ", ".join(f"{code(c)} ×{n}" for c, n in sorted(checks.items(), key=lambda kv: -kv[1])) or "–"


def page(name, body):
    links = "".join(f'<li><a href="{n}"{" aria-current=page" if n == name else ""}>{t}</a></li>'
                    for n, t in PAGES.items())
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy"
 content="default-src 'none'; style-src 'self' 'unsafe-inline'; img-src data:">
<title>{PAGES[name]} - efspi-uvm</title>
<link rel="icon" href="data:,">
<link rel="stylesheet" href="style.css">
</head>
<body>
<header><p>efspi-uvm</p>
<nav aria-label="Pages"><ul>{links}</ul></nav></header>
<main>
{body}</main>
<footer><p>Every result on this site is read from results/*.json in the
<a href="{REPO}">repository</a>; the commit and tool versions are on the
<a href="index.html#versions">overview</a>.</p></footer>
</body>
</html>
"""


# Markdown: the subset the docs use (headings, paragraphs, lists, tables, code, bold, links)

def link(match):
    label, target = match[1], html.unescape(match[2])
    if not target.startswith(("https://", "http://")):
        if ":" in target or target.startswith("/"):
            return label
        target = f"{REPO}/blob/main/docs/{target}"
    return f'<a href="{esc(target)}">{label}</a>'


def inline(text):
    parts = re.split(r"(`[^`]+`)", text.replace("\\|", "|"))
    for i, part in enumerate(parts):
        if i % 2:
            parts[i] = code(part[1:-1])
        else:
            part = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", link, esc(part))
            parts[i] = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", part)
    return "".join(parts)


def markdown(text):
    """HTML for one document, headings one level down because the page has its own h1."""
    out, title = [], ""
    for block in re.split(r"\n\s*\n", text.strip()):
        lines = block.splitlines()
        while lines and (heading := re.match(r"(#+) (.*)", lines[0])):
            level, title = len(heading[1]) + 1, heading[2]
            slug = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
            out.append(f'<h{level} id="{slug}">{inline(title)}</h{level}>\n')
            lines.pop(0)
        if not lines:
            continue
        if lines[0].startswith("|"):
            header, _, *rows = map(report.split_row, lines)
            out.append(table(title, header, [[inline(c) for c in row] for row in rows]))
        elif lines[0].startswith("- "):
            items = re.split(r"\n- ", "\n".join(lines)[2:])
            out.append("<ul>" + "".join(f"<li>{inline(' '.join(i.split()))}</li>\n" for i in items) + "</ul>\n")
        else:
            out.append(f"<p>{inline(' '.join(lines))}</p>\n")
    return "".join(out)


# Pages

def missing(name):
    return f"<p>{esc(report.not_run(name))}</p>\n"


def verdict(mutant, suite):
    return state("not run" if not mutant.get(suite) else "killed" if mutant[suite]["killed"] else "survived")


def trace(mutants):
    """The kill table as two logic traces, one slot per mutant: high is killed, low is survived."""
    slot = max(44, 8 * max(len(str(m["id"])) for m in mutants) + 14)
    left, width = 72, 72 + slot * len(mutants)
    lanes, slots = "", ""
    for lane, (suite, name) in enumerate(report.SUITES.items()):
        high, low = 32 + 84 * lane, 62 + 84 * lane
        lanes += (f'<text class="name" x="0" y="{high - 18}">{esc(name)}</text>'
                  f'<text x="{left - 8}" y="{high + 5}" text-anchor="end">killed</text>'
                  f'<text x="{left - 8}" y="{low + 4}" text-anchor="end">survived</text>\n')
        path, last = "", None
        for i, m in enumerate(mutants):
            x = left + slot * i
            if not m.get(suite):
                lanes += f'<path class="none" d="M{x} {(high + low) / 2}h{slot}"/>\n'
                last = None
                continue
            level = high if m[suite]["killed"] else low
            path += (f"M{x} {level}" if last is None else f"V{level}") + f"h{slot}"
            last = level
        lanes += f'<path class="{suite}" d="{path}"/>\n' if path else ""
    for i, m in enumerate(mutants):
        x = left + slot * i
        words = "; ".join(f"{name}: " + ("not run" if not m.get(suite) else
                                         "killed" if m[suite]["killed"] else "survived")
                          for suite, name in report.SUITES.items())
        slots += (f'<g><title>{esc(m["id"])}, {esc(m["class"])}. {esc(words)}</title>'
                  f'<path class="slot" d="M{x} 24v46m0 38v46"/>'
                  f'<rect class="hit" x="{x}" y="24" width="{slot}" height="150"/>'
                  f'<text x="{x + slot / 2}" y="170" text-anchor="middle">{esc(m["id"])}</text></g>\n')
    return (f'<div class="scroll" role="region" aria-label="Kill result per mutant" tabindex="0">'
            f'<svg class="trace" width="{width}" height="178" viewBox="0 0 {width} 178" role="img" '
            f'aria-label="Killed or survived, per mutant and testbench. The kill table has the same data.">\n'
            f"{slots}{lanes}</svg></div>\n")


def kill_groups(mutants):
    groups = report.outcomes(mutants)
    if not any(groups.values()):
        return ""
    return "<ul>\n" + "".join(f"<li>Killed by {report.OUTCOMES[k]}: {', '.join(map(esc, ids)) or 'none'}</li>\n"
                              for k, ids in groups.items()) + "</ul>\n"


def ratios(data):
    """[(what, hit, total)] for everything that has been measured, and what has not."""
    rows, absent = [], [report.not_run(name) for name, payload in data.items() if not payload]
    if data["regress"]:
        runs = data["regress"]["runs"]
        rows.append(("Regression runs as expected", sum(r["passed"] for r in runs), len(runs)))
    if data["coverage"]:
        rows.append(("Functional bins hit", *(data["coverage"]["functional"][k] for k in ("hit", "bins"))))
        rows += [(f"Code coverage, {k}", *(data["coverage"]["code"][k][n] for n in ("hit", "total")))
                 for k in report.KINDS]
    for kind, which in report.KILLS.items():
        for suite, name in report.SUITES.items() if data[kind] else ():
            hit, ran = report.killed(data[kind]["mutants"], suite)
            if ran:
                rows.append((f"Mutants killed, {which}, {name.lower()}", hit, ran))
            else:
                absent.append(f"Mutants, {which}, {name.lower()}: not run yet.")
        if visible := report.reached(data, kind):
            rows += [(f"The same, only mutants the vendor stimulus reaches, {name.lower()}",
                      *report.killed(visible, suite)) for suite, name in report.SUITES.items()]
    return rows, absent


def overview(data):
    body = """<h1>UVM verification of EF_SPI, an open-source SPI controller</h1>
<p>EF_SPI is an SPI controller from efabless with an APB bus interface. This UVM testbench checks it against a
reference model derived from the specification. Deliberate faults (mutants) are then put into copies of the
design to see which ones this testbench catches and which ones the vendor's own testbench catches.</p>
"""
    if data["killtable"]:
        body += trace(data["killtable"]["mutants"])
        body += '<p>Each slot is one mutant. The <a href="mutants.html">kill table</a> names the checks.</p>\n'
    rows, absent = ratios(data)
    body += '<h2 id="results">Results</h2>\n'
    if rows:
        body += table("Results", ["Measure", "Share", "Percent#", "Count#"],
                      [[esc(what), meter(hit, total), report.pct(hit, total), f"{hit} of {total}"]
                       for what, hit, total in rows])
    body += "".join(f"<p>{esc(line)}</p>\n" for line in absent)
    if data["regress"]:
        body += ('<h2 id="regression">Regression</h2>\n<p>A <code>bugNN_test</code> passes while the design still '
                 'shows that documented bug.</p>\n')
        body += table(
            "Runs per test", ["Test", "Result", "Passed#", "Failing seeds", "Checks that fired", "Seconds#"],
            [[code(name), state("failed" if t["failed"] else "passed"),
              f"{t['runs'] - len(t['failed'])} of {t['runs']}", ", ".join(map(str, t["failed"])) or "–",
              fired(t["checks"]), f"{t['seconds']:.1f}"]
             for name, t in report.by_test(data["regress"]["runs"]).items()])
    body += '<h2 id="versions">Commits and tool versions</h2>\n'
    if not any(data.values()):
        return body + "<p>Listed here once there are results.</p>\n"
    body += table("Result files", ["File", "Command", "Commit", "Date"],
                  [[code(f"results/{n}.json"), code(p["meta"]["command"]), code(p["meta"]["commit"][:12]),
                    esc(p["meta"]["date"])] for n, p in data.items() if p])
    if len(report.commits(data)) > 1:
        body += "<p>These files were measured at different commits.</p>\n"
    return body + table("Tools", ["Tool", "Version"],
                        [[esc(n), esc(" / ".join(v))] for n, v in report.tools(data).items()])


def coverage_page(data):
    coverage = data["coverage"]
    body = "<h1>Coverage per verification plan row</h1>\n"
    if not coverage:
        return body + missing("coverage")
    points = {f"{g['name']}.{p['name']}": p for g in coverage["functional"]["groups"] for p in g["points"]}
    rows, holes = [], []
    for i, feature, entry in report.coverage_rows(coverage):
        if not entry:
            rows.append([esc(i), inline(feature), "", "–", "–", state("not measured"), "–"])
            continue
        bins, percent = report.share(entry, "bins")
        rows.append([esc(i), inline(feature), meter(entry["hit"], entry["bins"]), percent, bins,
                     state(entry["status"]), esc(entry["reason"]) or "–"])
        for item in entry["items"]:
            if unhit := points[item]["missing"]:
                holes.append([esc(i), code(item), len(unhit), ", ".join(map(code, unhit))])
    bins, percent = report.share(coverage["functional"], "bins")
    body += (f"<p>{bins} functional bins hit, {percent}. "
             f'The plan itself is <a href="{REPO}/blob/main/docs/VPLAN.md">docs/VPLAN.md</a>.</p>\n')
    body += table("Functional coverage by plan row",
                  ["Row", "Feature", "Share hit", "Coverage#", "Bins#", "Status", "Reason"], rows)
    if holes:
        body += '<h2 id="missing">Bins not hit</h2>\n'
        body += table("Bins not hit", ["Row", "Item", "Count#", "Bins"], holes)
    simulator = coverage["meta"]["tools"].get("verilator", "simulator not recorded")
    body += '<h2 id="code">Code coverage</h2>\n' + table(
        f"Code coverage of the design, {simulator}", ["Kind", "Share hit", "Coverage#", "Points#"],
        [[k.capitalize(), meter(c["hit"], c["total"]), *reversed(report.share(c))]
         for k in report.KINDS for c in [coverage["code"][k]]])
    return body + "<h3>By file</h3>\n" + table(
        "Code coverage by file", ["File", *(f"{k.capitalize()}#" for k in report.KINDS)],
        [[code(path), *(report.share(c[k])[1] for k in report.KINDS)]
         for path, c in coverage["code"]["files"].items()])


def mutants_page(data):
    body = ("<h1>Mutants killed by each testbench</h1>\n"
            "<p>Each mutant is one deliberate fault in a copy of the design. Each set was frozen and hashed before "
            "either testbench ran it. A testbench kills a mutant when at least one of its runs fails.</p>\n"
            "<p>The first set was measured before the checks were extended, the second one after that. It holds "
            "faults in the areas where the first version of this testbench was blind.</p>\n")
    return body + "".join(kill_section(data, kind, which) for kind, which in report.KILLS.items())


def kill_section(data, kind, which):
    kills = data[kind]
    body = f'<h2 id="{kind}">{which.capitalize()}</h2>\n'
    if not kills:
        return body + missing(kind)
    mutants, rows = kills["mutants"], []
    body += trace(mutants) + kill_groups(mutants)
    for m in mutants:
        row = [esc(m["id"]), esc(m["class"]), f"{esc(m['description'])}<br>{code(m['file'])}"]
        for suite in report.SUITES:
            s = m.get(suite)
            row += [verdict(m, suite) + (f"<br>{s['failed']} of {s['runs']} runs failed" if s else ""),
                    fired(s["checks"]) if s else "–"]
        rows.append(row)
    body += table(
        "Verdict per mutant, with the checks that fired and how often",
        ["Mutant", "Class", "Change", "This testbench", "Checks", "Vendor testbench", "Checks"], rows)
    return body + table(
        "Tests and seeds run on every mutant", ["Testbench", "Tests and seeds"],
        [[esc(name), " ".join(map(code, kills["suites"][s])) or "–"] for s, name in report.SUITES.items()
         if s in kills["suites"]])


def bugs_page(_):
    issues = (ROOT / "docs/SPEC_ISSUES.md").read_text().split("\n## Entry template")[0]
    return "<h1>Bugs and spec issues</h1>\n" + markdown((ROOT / "docs/BUG_LOG.md").read_text()) + markdown(issues)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--out", type=pathlib.Path, default=ROOT / "build/site/public")
    ap.add_argument("--results", type=pathlib.Path, default=ROOT / "results")
    args = ap.parse_args()

    data = report.load(args.results)
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "style.css").write_text(CSS)
    for name, build in zip(PAGES, (overview, coverage_page, mutants_page, bugs_page)):
        (args.out / name).write_text(page(name, build(data)))
    print(f"site: {len(PAGES)} pages in {args.out}")


if __name__ == "__main__":
    main()

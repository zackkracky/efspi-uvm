"""results.py: write a results/*.json file together with what is needed to reproduce it."""
import datetime
import json
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOOLS = pathlib.Path(os.environ.get("TOOLS", pathlib.Path.home() / "tools"))
SOURCES = ["Makefile", "dut", "tb", "scripts", "mutants", "vendor_tb"]     # what a result depends on


def output(*cmd, cwd=ROOT):
    """First line a command prints, or None when it cannot run."""
    try:
        text = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, check=True).stdout
    except (OSError, subprocess.CalledProcessError):
        return None
    return text.splitlines()[0].strip() if text.strip() else ""


def dirty():
    """Changed or untracked source files; a result from such a tree cannot be reproduced."""
    status = subprocess.run(["git", "status", "--porcelain", "--", *SOURCES], cwd=ROOT,
                            capture_output=True, text=True, check=True).stdout
    return [line[3:] for line in status.splitlines()
            if (ROOT / line[3:]).is_dir() or (ROOT / line[3:]).stat().st_size]


def meta():
    uvm = pathlib.Path(os.environ.get("UVM_HOME", TOOLS / "src/uvm-verilator-org"))
    verilator = os.environ.get("VERILATOR", str(TOOLS / "verilator-5.054/bin/verilator"))
    solver = os.environ.get("VERILATOR_SOLVER", str(TOOLS / "z3-5.3.3/bin/z3")).split()[0]
    versions = {
        "verilator": output(verilator, "--version"),
        "uvm": f"verilator/uvm {output('git', 'rev-parse', '--short', 'HEAD', cwd=uvm)} (IEEE 1800.2-2020)",
        "z3": output(solver, "--version"),
        "iverilog": output("iverilog", "-V"),
        "python": sys.version.split()[0],
    }
    return {
        "command": " ".join([pathlib.Path(sys.argv[0]).name, *sys.argv[1:]]).replace(f"{ROOT}/", ""),
        "commit": output("git", "rev-parse", "HEAD"),
        "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        "tools": {name: re.sub(r"\s+", " ", v) for name, v in versions.items() if v},
    }


def write(path, payload):
    """Write payload plus meta. Files under results/ are refused while the sources are uncommitted."""
    path = pathlib.Path(path)
    if (ROOT / "results") in path.resolve().parents and (changed := dirty()):
        sys.exit(f"results.py: commit first, {path} would not be reproducible: {' '.join(changed)}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps({"meta": meta(), **payload}, indent=1) + "\n")

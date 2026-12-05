#!/usr/bin/env bash
# Run the upstream EF_SPI cocotb/uvm-python testbench at pinned commits, without Docker.
#
#   vendor_tb/run.sh [--test NAME] [--seed N] [--macros "-DX -DY"] [--fetch-only] [--clean]
#
# Upstream drives this flow through verify/uvm-python/Makefile, which includes
# EF_UVM/Makefile.test and runs iverilog and vvp inside the efabless/dv:cocotb
# image. The two commands below are those in Makefile.test:42 and :53; no
# upstream file is copied or patched, only fetched and run.
set -euo pipefail

SPI_URL=https://github.com/efabless/EF_SPI.git
SPI_COMMIT=33584f03b7b928a18c146d9de489cac04c0db307    # main, 2025-02-06
UTIL_URL=https://github.com/efabless/EF_IP_UTIL.git
UTIL_COMMIT=a2b3fb666b2e6e26d733c1086abd027871092cb8   # tag EF_IP_UTIL-v1.0.0, 2025-01-13
UVM_URL=https://github.com/efabless/EF_UVM.git
UVM_COMMIT=2d5b1e302afb75007e972653198a298cb2d35e59    # EF_UVM HEAD on 2026-11-29; the
                                                       # upstream Makefile clones it unpinned

here=$(cd "$(dirname "$0")" && pwd)
WORK=${VTB_WORK:-$here/work}        # clones, venv and sim output; never tracked
VENV=${VTB_VENV:-$WORK/venv}
PYTHON=${PYTHON:-python3}
TEST=MISO_MOSI_test                 # TESTS in verify/uvm-python/Makefile:35
SEED=1                              # cocotb reads RANDOM_SEED
MACROS=""                           # extra iverilog -D flags, e.g. -DCLKG_GENERIC
mode=run

die() { echo "run.sh: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --test)   TEST=$2; shift 2 ;;
    --seed)   SEED=$2; shift 2 ;;
    --macros) MACROS=$2; shift 2 ;;
    --fetch-only) mode=fetch; shift ;;
    --clean)  mode=clean; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) die "unknown option $1" ;;
  esac
done

if [ "$mode" = clean ]; then rm -rf "$WORK"; echo "run.sh: removed $WORK"; exit 0; fi

# Shallow-fetch exactly one commit; refuse anything else. Re-fetch if the pin moved.
fetch() {  # url commit dir
  if [ -d "$3/.git" ] && [ "$(git -C "$3" rev-parse HEAD 2>/dev/null)" = "$2" ]; then return; fi
  rm -rf "$3"; mkdir -p "$3"; git init -q "$3"
  git -C "$3" fetch -q --depth 1 "$1" "$2"
  git -C "$3" checkout -q FETCH_HEAD
  [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || die "$1: got $(git -C "$3" rev-parse HEAD), want $2"
  echo "run.sh: fetched $1 at $2"
}
SPI=$WORK/EF_SPI
fetch "$SPI_URL"  "$SPI_COMMIT"  "$SPI"
fetch "$UTIL_URL" "$UTIL_COMMIT" "$SPI/ip/EF_IP_UTIL"       # path in EF_SPI ip/dependencies.json
fetch "$UVM_URL"  "$UVM_COMMIT"  "$SPI/verify/uvm-python/EF_UVM"   # pre-placed, so the
                                                                   # Makefile's HEAD clone is skipped

# Pinned venv instead of the Docker image; pip freeze is kept next to the clones as evidence.
if [ ! -x "$VENV/bin/python" ]; then
  "$PYTHON" -m venv "$VENV"
  "$VENV/bin/pip" -q install --upgrade pip setuptools wheel
  "$VENV/bin/pip" -q install -r "$here/requirements.txt"
  "$VENV/bin/pip" freeze > "$WORK/pip-freeze.txt"
  echo "run.sh: built $VENV ($("$VENV/bin/python" --version))"
fi

[ "$mode" = fetch ] && { echo "run.sh: fetch only, nothing run"; exit 0; }

UVM_PY_DIR=$SPI/verify/uvm-python
BUS_TYPE=APB
# Word-split so that padding in --macros cannot change the build key below
set -- -DBUS_TYPE_APB $MACROS
RTL_MACROS="$*"
# VERILOG_SOURCES, verify/uvm-python/Makefile:4-9 (all three wrappers compile; top.v picks one)
SOURCES="$UVM_PY_DIR/top.v
  $SPI/hdl/rtl/bus_wrappers/EF_SPI_AHBL.v
  $SPI/hdl/rtl/bus_wrappers/EF_SPI_APB.v
  $SPI/hdl/rtl/bus_wrappers/EF_SPI_WB.v
  $SPI/ip/EF_IP_UTIL/hdl/ef_util_lib.v
  $SPI/hdl/rtl/spi_master.v
  $SPI/hdl/rtl/EF_SPI.v"

# One build per macro set, so a --macros change can never reuse a stale sim.vvp
key=$(printf '%s' "$RTL_MACROS" | sha256sum | cut -c1-8)
COMP=$WORK/sim/compile-$key
SIM_PATH=$WORK/sim/$TEST-seed$SEED-$key
mkdir -p "$COMP" "$SIM_PATH"

if [ ! -f "$COMP/sim.vvp" ]; then
  echo "run.sh: iverilog ($RTL_MACROS)"
  ( cd "$UVM_PY_DIR" && iverilog -g2012 -Ttyp $RTL_MACROS $SOURCES -o "$COMP/sim.vvp" -s top )
fi

# create_top_py, Makefile.test:91-95
cat > "$SIM_PATH/top_module.py" <<EOF
from os import path
import sys
sys.path.append(path.abspath('$UVM_PY_DIR'))
from test_lib import *
EOF

# Makefile.test:53. Deviations, both forced by running outside the image: the cocotb VPI
# library comes from cocotb-config, and COCOTB_RESULTS_FILE is exported (upstream passes it
# as a bare vvp argument, where only +plusargs reach the simulation).
lib_dir=$("$VENV/bin/cocotb-config" --lib-dir)
echo "run.sh: vvp $TEST seed=$SEED"
set +e
( cd "$SIM_PATH" && \
  PATH="$VENV/bin:$PATH" MODULE=top_module RANDOM_SEED="$SEED" \
  PYTHONIOENCODING=utf-8 LANG=C.UTF-8 LC_ALL=C.UTF-8 \
  COCOTB_RESULTS_FILE="$SIM_PATH/results.xml" \
  vvp -M "$lib_dir" -m libcocotbvpi_icarus "$COMP/sim.vvp" \
    +UVM_TESTNAME="$TEST" +TEST_PATH="$SIM_PATH" \
    +YAML_FILE="$SPI/EF_SPI.yaml" +BUS_TYPE="$BUS_TYPE" > "$SIM_PATH/test.log" 2>&1 )
rc=$?
set -e

# Upstream decides pass/fail by grepping the log (Makefile.test:55-64); vvp's exit code is
# not a verdict, so both are reported.
if grep -q "UVM TEST FAIL" "$SIM_PATH/test.log"; then verdict=FAIL
elif grep -q "UVM TEST PASSED" "$SIM_PATH/test.log"; then verdict=PASS
else verdict=UNKNOWN; fi
grep -E "UVM TEST (PASSED|FAIL)|UVM_(ERROR|FATAL|WARNING) *:" "$SIM_PATH/test.log" | tail -6 || true
echo "vendor-tb: $TEST seed=$SEED macros='$RTL_MACROS' $verdict (vvp rc=$rc, log $SIM_PATH/test.log)"
[ "$verdict" = PASS ] || exit 1

#!/usr/bin/env bash
# gen_ral.sh [OUT_DIR]: EF_SPI.yaml -> SystemRDL -> UVM register package (default tb/ral)
# Tools come from a pinned venv, built on first use. Generated files are never hand-edited.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:-$root/tb/ral}
VENV_RDL=${VENV_RDL:-$HOME/tools/venv-rdl}
YAML=$root/dut/EF_SPI/EF_SPI.yaml

if [ ! -x "$VENV_RDL/bin/peakrdl" ]; then
  python3 -m venv "$VENV_RDL"
  "$VENV_RDL/bin/pip" -q install -r "$root/scripts/ral-requirements.txt"
fi

mkdir -p "$OUT"
"$VENV_RDL/bin/python" "$root/scripts/yaml2rdl.py" "$YAML" "$OUT/efspi.rdl"
"$VENV_RDL/bin/peakrdl" uvm "$OUT/efspi.rdl" --use-factory -o "$OUT/efspi_ral_pkg.sv"
echo "gen_ral: $OUT/efspi_ral_pkg.sv ($(grep -c '@ 0x' "$OUT/efspi.rdl") registers)"

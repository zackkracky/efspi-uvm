# Toolchain

Versions and build steps for the pinned toolchain. Every version below was printed by running the
tool on the machine named in the column; nothing here is quoted from a package index.

"Unverified:" marks a detail that was not recorded at install time. Each one names the check that
would settle it. A label is only removed by running that check and recording the result.

Paths are written `~/tools/...` or `$HOME/...`. The toolchain is not installed inside the repository.

## Hosts the toolchain has been built on

| Item | First build (2026-11-29) | Second build (2026-12-03) | Command |
|---|---|---|---|
| OS | Ubuntu 24.04.5 LTS (WSL2) | Ubuntu 26.04.1 LTS (WSL2, kernel 6.6.87.2-microsoft-standard-WSL2) | `grep PRETTY_NAME /etc/os-release; uname -r` |
| glibc | 2.39 (2.39-0ubuntu8.9) | 2.43 (2.43-2ubuntu2.7) | `ldd --version` |
| g++ | 13.3.0 | 15.2.0 (15.2.0-16ubuntu1) | `g++ --version` |
| GNU Make | 4.3 | 4.4.1 | `make --version` |
| git | 2.43.0 | 2.53.0 | `git --version` |
| Python (system) | 3.12.3 | 3.14.4 | `python3 --version` |
| gh | 2.45.0-1ubuntu0.3 | 2.46.0-4 | `dpkg-query -W gh` |

Unverified: the `gh` versions are apt package versions; `gh --version` was not run on either host.

The DUT lint result is identical on both hosts: 19 warnings, 0 errors, exit 1, split 15
WIDTHEXPAND + 2 PINMISSING + 1 WIDTHTRUNC + 1 CASEINCOMPLETE.

## Pinned tools

| Tool | Version | Path | Used for |
|---|---|---|---|
| Verilator | 5.054 2026-11-01, tag v5.054, commit bbb60a403932a9f695cb6ff001ceb73de6ad9234; COROUTINES=1 | `~/tools/verilator-5.054/bin/verilator` | Project simulator |
| Z3 | 5.3.3, 64 bit, build hashcode 430d19e697e2ec9bad79ff210d41b4a7a5fcfa3e | `~/tools/z3-5.3.3/bin/z3` (not on PATH) | SMT solver for `randomize()` |
| UVM library | github.com/verilator/uvm, commit 656f20d087370a7c742e00188d20bbf30fa95339 (2025-11-10), Accellera 1800.2-2020 3.1 | `~/tools/src/uvm-verilator-org` | UVM for Verilator, with DPI |
| UVM (rejected) | github.com/antmicro/uvm-verilator, commit 795b5f263c5d440c26e6d3598b406d44dd23fbd9 (2023-09-20) | `~/tools/src/uvm-antmicro` | Comparison only; optional |
| Icarus Verilog | 12.0 (stable); apt 12.0-2build2 on the first host, 12.0-3 on the second | `/usr/bin/iverilog` | Vendor testbench |
| lcov / genhtml | LCOV 2.0-1 (apt 2.0-4ubuntu2) on the first host; not installed on the second | `/usr/bin` | Code coverage HTML |
| Verilator (apt) | 5.020 on the first host, 5.032 on the second | `/usr/bin/verilator` | Lint cross-check only; the two apt versions are not interchangeable as a baseline |
| Verible | v0.0-4318-g18044dc8 on the second host | `~/tools/verible-v0.0-4318` | Advisory style lint, not part of `make lint` |
| Docker | not installed on either host | - | Not used; the vendor testbench runs natively |

## Python virtual environments

Exact pins are the `pip freeze` output kept with the migration bundle as
`requirements/venv-rdl.txt` and `requirements/venv-vendor-tb.txt` (not tracked in this repository).

| venv | Python | Key packages |
|---|---|---|
| `~/tools/venv-rdl` | 3.12.3 on the first host | peakrdl 1.5.0, peakrdl-uvm 2.4.0, systemrdl-compiler 1.33.0, plus the cli, html, ipxact, regblock, cheader and systemrdl plugins |
| `~/tools/venv-vendor-tb` | 3.12.3 on the first host | cocotb 1.9.2, uvm-python 0.4.0, cocotb-coverage 1.2.0, cocotb-bus 0.2.1, tabulate 0.9.0, PyYAML 6.0.4 |

Checked 2026-12-05 on the second host: the vendor-testbench pins do install on Python 3.14.4 and
the testbench then passes (MISO_MOSI_test, seed 1, `** UVM TEST PASSED **`, UVM_ERROR 0,
UVM_FATAL 0, 505 UVM_WARNING, 2m39s wall). cocotb 1.9.2 publishes no cp314 wheel, so pip builds
`cocotb-1.9.2.tar.gz` into `cocotb-1.9.2-cp314-cp314-linux_x86_64.whl`; that needs the Python
headers, `/usr/include/python3.14/Python.h` from `libpython3.14-dev`, which is not in the apt list
in step 1 below. Resolved pins are in `vendor_tb/work/pip-freeze.txt`: the six from
`vendor_tb/requirements.txt` plus find_libpython 0.5.1, packaging 26.4, python-constraint 1.4.0 and
regex 2026.12.2.

The vendor-testbench venv is no longer installed by hand: `vendor_tb/run.sh` creates it under
`vendor_tb/work/venv` from `vendor_tb/requirements.txt` (both tracked), so `~/tools/venv-vendor-tb`
is only the first host's copy. `scripts/gen_ral.sh` (`make ral`) does the same for `~/tools/venv-rdl`
from `scripts/ral-requirements.txt`. Checked 2026-12-25 on the second host: the pins install on
Python 3.14.4 and the generated package compiles with Verilator 5.054 and verilator/uvm 656f20d.

## Vendor testbench source trees (pinned)

| Tree | Remote | Commit |
|---|---|---|
| `~/tools/src/EF_SPI-33584f0` | https://github.com/efabless/EF_SPI.git | 33584f03b7b928a18c146d9de489cac04c0db307 (2025-02-06) |
| `~/tools/src/EF_SPI-33584f0/ip/EF_IP_UTIL` | https://github.com/efabless/EF_IP_UTIL.git | a2b3fb666b2e6e26d733c1086abd027871092cb8 (tag EF_IP_UTIL-v1.0.0) |
| `~/tools/src/EF_UVM` | https://github.com/efabless/EF_UVM.git | 2d5b1e302afb75007e972653198a298cb2d35e59 (2025-01-13) |
| `~/tools/src/EF_SPI-33584f0/verify/uvm-python/EF_UVM` | cloned from the local `~/tools/src/EF_UVM` | 2d5b1e302afb75007e972653198a298cb2d35e59 |

Those paths are the first host's by-hand copies. On any host, `vendor_tb/run.sh` fetches the same
three commits into `vendor_tb/work/` and verifies each one after checkout; the commits are pinned in
the script, not here.

## Install and build

### 1. apt packages

Needed for the Verilator build and the rest of the flow. On Ubuntu 26.04 the following were absent
from a fresh install and had to be added: autoconf, bison, flex, help2man, libfl2, libfl-dev,
python3-venv, unzip, lcov.

```bash
sudo apt update
sudo apt install -y git make autoconf g++ flex bison help2man perl python3 python3-venv python3-pip \
  python3-dev libfl2 libfl-dev zlib1g zlib1g-dev ccache iverilog lcov unzip gh
```

`python3-dev` is in the list because cocotb has no wheel for Python 3.14 and its sdist needs
`/usr/include/python3.14/Python.h`, which comes from `libpython3.14-dev`. `lcov` is still absent on
the second host, so `make cov` reports code coverage without the HTML step.

Unverified: that this set is complete; check by running each build step below.

Optional, not installed on either host: libgoogle-perftools-dev (tcmalloc, speed only), mold,
numactl, perl-doc. The apt `verilator` package is optional and is only a lint cross-check.

`ccache` needs a writable cache directory. Where the default `~/.cache/ccache` is not writable, a
`verilator --binary` build fails at `verilated.o` with `ccache: error: Read-only file system`. Set
`CCACHE_DIR` to a writable path before building in a restricted environment.

### 2. Z3 5.3.3

The archive unpacks to a top directory `z3-5.3.3-x64-glibc-2.39/` (checked with `unzip -l`).
The glibc-2.39 build runs unchanged on glibc 2.43.

```bash
mkdir -p ~/tools/dl/z3-5.3.3 && cd ~/tools/dl/z3-5.3.3
curl -fLO https://github.com/Z3Prover/z3/releases/download/z3-5.3.3/z3-5.3.3-x64-glibc-2.39.zip
echo "d56f60b06f432f33de5810f7f1a384a339131f361e2d54d08ea83eea14326880  z3-5.3.3-x64-glibc-2.39.zip" | sha256sum -c
unzip -q z3-5.3.3-x64-glibc-2.39.zip -d ~/tools && mv ~/tools/z3-5.3.3-x64-glibc-2.39 ~/tools/z3-5.3.3
~/tools/z3-5.3.3/bin/z3 --version   # expect: Z3 version 5.3.3 - 64 bit
```

### 3. Verilator 5.054 from source

The solver is selected with `--with-solver`, which compiles an absolute path into the binary. That
path is host-specific, so Verilator must be rebuilt on each machine rather than copied. Passing
`VERILATOR_SOLVER=` on the configure line does nothing: configure ignores it, the build completes,
and the result has no solver.

```bash
mkdir -p ~/tools/src && cd ~/tools/src
git clone https://github.com/verilator/verilator.git verilator-5.054
cd verilator-5.054 && git checkout v5.054   # commit bbb60a403932a9f695cb6ff001ceb73de6ad9234
autoconf
./configure --prefix="$HOME/tools/verilator-5.054" \
  --with-solver="$HOME/tools/z3-5.3.3/bin/z3 --in" > ../configure-5.054.log 2>&1
make -j"$(nproc)" > ../build-5.054.log 2>&1
make install > ../install-5.054.log 2>&1
```

Check the configure log before trusting the build; a missing solver is not an error there:

```bash
grep -E "checking for (z3|SMT solver)" ~/tools/src/configure-5.054.log   # expect both: yes
~/tools/verilator-5.054/bin/verilator --version                 # expect: Verilator 5.054 2026-11-01 rev v5.054
~/tools/verilator-5.054/bin/verilator -V | grep VERILATOR_SOLVER # expect the absolute z3 path, not blank
```

A build whose solver is absent still runs. `randomize()` returns 0, the run prints
`Unable to communicate with SAT solver`, and the simulation exits 0, so a regression can report
success while every randomisation has failed. Any target that runs constrained randomisation must
check the solver first. `VERILATOR_SOLVER` set in the environment overrides the compiled-in path and
is the fallback when a rebuild is not possible.

The second host is in exactly that state. Checked 2026-12-05: `verilator -V | grep
VERILATOR_SOLVER` prints `VERILATOR_SOLVER   =`, blank, and no configure log was kept under
`~/tools/src`, so the build has no compiled-in solver. Measured on one class with two 8-bit `rand`
fields and `a + b == 100; a > b`, same binary, three `randomize()` calls:

| `VERILATOR_SOLVER` | Result |
|---|---|
| unset | `execvp(z3): No such file or directory`, `Subprocess command 'z3 --in' failed: exit status 127`, `Unable to communicate with SAT solver`; `randomize()` returns 0, `a` and `b` stay 0 |
| `$HOME/tools/z3-5.3.3/bin/z3 --in` | 80/20, 63/37, 62/38; both constraints hold on every call |

Until that build is replaced, every Verilator run on this host must export `VERILATOR_SOLVER`. The
`Makefile` sets it on both the build and the run line of `make sim`, so the project flow is covered;
a hand-written `verilator` command is not.

Unverified: the `make -j` job count used on the first host (not in the logs); any value works.

### 4. UVM library

```bash
cd ~/tools/src
git clone https://github.com/verilator/uvm.git uvm-verilator-org
git -C uvm-verilator-org checkout 656f20d087370a7c742e00188d20bbf30fa95339
# optional, comparison only:
git clone https://github.com/antmicro/uvm-verilator.git uvm-antmicro
git -C uvm-antmicro checkout 795b5f263c5d440c26e6d3598b406d44dd23fbd9
```

Build flags: `--binary --timing --vpi +incdir+src src/uvm_pkg.sv src/dpi/uvm_dpi.cc`.

### 5. Python virtual environments

Unverified: the original pip commands were not recorded; these reproduce the frozen package sets.

```bash
make ral                                 # builds ~/tools/venv-rdl on first use
~/tools/venv-rdl/bin/peakrdl --version   # expect: 1.5.0
python3 -m venv ~/tools/venv-vendor-tb
~/tools/venv-vendor-tb/bin/python -m pip install -r requirements/venv-vendor-tb.txt
```

### 6. Vendor testbench trees

No manual step: `vendor_tb/run.sh` fetches the three pinned commits into `vendor_tb/work/`
(untracked), builds the venv from step 5 there and runs the testbench.

```bash
vendor_tb/run.sh --fetch-only   # clones and venv, nothing run
make vendor-tb                  # MISO_MOSI_test, seed 1
make vendor-tb TEST=MOSI_stress_test SEED=7
```

Each fetch checks out one commit and refuses a mismatch, so the trees cannot drift; the upstream
`verify/uvm-python/Makefile` clones EF_UVM unpinned, which is why it is placed before that runs.
The first-host trees under `~/tools/src/EF_SPI-33584f0` are the same commits by hand and are no
longer needed.

### 7. Verible

Release archive v0.0-4318-g18044dc8, unpacked to `~/tools/verible-v0.0-4318`. The two settings match
the style of this repository; the formatter is not used, it undoes the alignment.

```bash
~/tools/verible-v0.0-4318/bin/verible-verilog-lint \
  --rules=line-length=length:110,-parameter-name-style $(find tb -name '*.sv' -not -path 'tb/ral/*')
```

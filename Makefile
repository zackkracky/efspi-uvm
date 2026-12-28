# efspi-uvm entry points. Every tool path is a variable; override it on the command line:
#   make lint VERILATOR=/usr/bin/verilator
# Run `make` or `make help` for the target list.
SHELL := /bin/bash

TOOLS      ?= $(HOME)/tools
VERILATOR  ?= $(TOOLS)/verilator-5.054/bin/verilator
# No comments after a path below: make keeps the spaces before '#' as part of the value.
# UVM_HOME: verilator/uvm 656f20d, IEEE 1800.2-2020. VENV_RDL: peakrdl, peakrdl-uvm.
# SOLVER: constrained randomize() needs it.
UVM_HOME   ?= $(TOOLS)/src/uvm-verilator-org
VENV_RDL   ?= $(TOOLS)/venv-rdl
SOLVER     ?= $(TOOLS)/z3-5.3.3/bin/z3 --in

BUILD   ?= build
DUT_F   ?= dut/rtl.f
# Gated clock config: without this, ef_util_lib.v:391 ties clk_o to clk and the GCLK register
# has no effect. With it, line 389 gates (clk & clk_en). The vendor testbench passes its five
# tests in both configs, so both testbenches run gated and GCLK is exercised.
# DUT_DEFINES is Verilator syntax, VTB_MACROS the iverilog spelling of the same config.
DUT_DEFINES ?= +define+CLKG_GENERIC
VTB_MACROS  ?= -DCLKG_GENERIC
DUT_TOP ?= EF_SPI_APB
TB_F    ?= tb/tb.f
TB_TOP  ?= tb_top
RAL_OUT ?= tb/ral
CASE    ?= sck_idle pr_min pr_odd rx_collision tx_full rx_full regs unspecified
TEST    ?= hello_test
SEED    ?= 1
N       ?= 20
JOBS    ?= $(shell nproc)
# A compile job of the UVM library needs up to 1 GB
BUILD_JOBS ?= 4
# Where regress, cov and killtable write their JSON; RESULTS=results needs a committed tree
RESULTS ?= $(BUILD)/results
SUITE   ?= hello_test:1 reg_reset_test:1 reg_bit_bash_test:1 smoke_test:1-2 fifo_test:1-3 irq_test:1-6 \
           ctrl_test:1-3 addr_test:1-3 reset_test:1-6 bug05_test:1 bug06_test:1 bug08_test:1 random_test:1-$(N)

UVM_SRC   := $(UVM_HOME)/src/uvm_pkg.sv $(UVM_HOME)/src/dpi/uvm_dpi.cc
# --vpi: the UVM DPI code needs it. --x-initial unique: power-up values are random per seed.
# -O0: an optimised build of the UVM library costs more time than the tests save.
SIM_FLAGS ?= --binary --timing --vpi --assert -j $(BUILD_JOBS) -Wno-fatal --x-initial unique \
             --timescale 1ns/1ps $(COV_FLAGS) -MAKEFLAGS OPT_FAST=-O0 -MAKEFLAGS OPT_SLOW=-O0 \
             -MAKEFLAGS OPT_GLOBAL=-O0
SIM_DIR   ?= $(BUILD)/sim
SIM_DEPS   = $(DUT_F) $(shell cat $(DUT_F)) $(shell find tb -name '*.sv' -o -name '*.f')
export VERILATOR_SOLVER := $(SOLVER)

.PHONY: help lint lint-dut lint-tb ral build sim regress cov vendor-tb repro wave repro-check dut-check \
        mutants killtable killtable2 reach report site clean distclean
.DEFAULT_GOAL := help

help:
	@sed -n 's/^#> //p' Makefile

#> lint              lint dut/ (warnings recorded, not fatal) and tb/ (-Wall, fatal)
lint: lint-dut lint-tb

lint-dut:
	@mkdir -p $(BUILD)
	@# dut/ is vendored and never edited, so upstream warnings cannot be fixed here:
	@# -Wno-fatal keeps them non-fatal and the count is recorded. Errors still fail.
	$(VERILATOR) --lint-only -Wno-fatal --top-module $(DUT_TOP) $(DUT_DEFINES) -f $(DUT_F) \
	  2> $(BUILD)/lint-dut.log
	@printf 'lint dut: %s warnings, %s errors (%s)\n' \
	  "$$(grep -c '^%Warning' $(BUILD)/lint-dut.log)" \
	  "$$(grep -c '^%Error'   $(BUILD)/lint-dut.log)" "$(BUILD)/lint-dut.log"

# In class code a member used through a handle, or an output argument nobody needs, counts as unused
TB_NOISE := ^%Warning-(UNUSEDSIGNAL|UNDRIVEN): tb/(agents|cov|env|ral|refmodel|seqs|tests)/

lint-tb:
	@mkdir -p $(BUILD)
	@# The DUT and UVM sources compile in the same run, so warnings are judged by path: one in
	@# tb/ is fatal, one in third-party code is not ours to fix. TB_NOISE: docs/TOOL_GAPS.md row 11.
	@$(VERILATOR) --lint-only -Wall -Wno-fatal --timing --timescale 1ns/1ps $(DUT_DEFINES) \
	  --top-module $(TB_TOP) +incdir+$(UVM_HOME)/src $(UVM_HOME)/src/uvm_pkg.sv \
	  -f $(DUT_F) -f $(TB_F) > $(BUILD)/lint-tb.log 2>&1 \
	  || { grep -A4 '^%Error' $(BUILD)/lint-tb.log; exit 1; }
	@! grep -E '^%Warning-[A-Z0-9]+: tb/' $(BUILD)/lint-tb.log | grep -vE '$(TB_NOISE)'
	@echo "lint tb: 0 warnings in tb/ ($(BUILD)/lint-tb.log)"

#> ral               generate tb/ral from EF_SPI.yaml (PeakRDL)
ral:
	VENV_RDL=$(VENV_RDL) scripts/gen_ral.sh $(RAL_OUT)

#> build             compile the testbench once; every test and seed runs from this binary
build: $(SIM_DIR)/sim

$(SIM_DIR)/sim: $(SIM_DEPS)
	@mkdir -p $(BUILD)
	@echo "build: $(SIM_DIR) (log: $(SIM_DIR).log)"
	@$(VERILATOR) $(SIM_FLAGS) $(DUT_DEFINES) --Mdir $(SIM_DIR) -o sim --top-module $(TB_TOP) \
	  +incdir+$(UVM_HOME)/src $(UVM_SRC) -f $(DUT_F) -f $(TB_F) > $(SIM_DIR).log 2>&1 \
	  || { grep -A4 -E '^%Error|error:' $(SIM_DIR).log | head -40; exit 1; }

#> sim TEST= SEED=   run one UVM test and print its log
sim: build
	@scripts/regress.py --bin $(SIM_DIR)/sim --show $(TEST):$(SEED)

#> regress N=        run the whole suite in parallel, random_test with seeds 1..N; writes regress.json
regress: build
	@scripts/regress.py --bin $(SIM_DIR)/sim --jobs $(JOBS) --json $(RESULTS)/regress.json $(SUITE)

#> cov N=            same suite on a build with coverage; writes coverage.json
# Power-up values are 0 here: random ones settle at time 0 and would count as toggles.
cov:
	@$(MAKE) --no-print-directory build SIM_DIR=$(BUILD)/simcov COV_FLAGS="--coverage tb/cov/coverage.vlt"
	@mkdir -p $(BUILD)/covlogs && rm -f $(BUILD)/covlogs/*.dat
	@scripts/regress.py --bin $(BUILD)/simcov/sim --logdir $(BUILD)/covlogs --jobs $(JOBS) --coverage \
	  --arg +verilator+rand+reset+0 $(SUITE)
	@scripts/coverage.py '$(BUILD)/covlogs/*.dat' --json $(RESULTS)/coverage.json

#> vendor-tb TEST=   run the upstream cocotb/uvm-python testbench at its pinned commits
vendor-tb: TEST := MISO_MOSI_test
vendor-tb:
	@# VTB_MACROS= runs the upstream configuration instead of the gated one
	vendor_tb/run.sh --test $(TEST) --seed $(SEED) --macros "$(VTB_MACROS)"

#> repro CASE=       standalone reproductions of the logged DUT bugs (docs/BUG_LOG.md), on Icarus
repro:
	@mkdir -p $(BUILD)/repro
	iverilog -g2012 $(VTB_MACROS) -s dut_repro -o $(BUILD)/repro/repro.vvp \
	  $$(cat $(DUT_F)) scripts/repro/dut_repro.sv
	@for c in $(CASE); do vvp -n $(BUILD)/repro/repro.vvp +CASE=$$c $(if $(VCD),+VCD=$(VCD)) || exit 1; done

#> wave              redraw the annotated BUG-05 waveform in docs/img from the pr_min reproduction
SRO := dut_repro.u_dut.instance_to_wrap.spi_master.sro[0]
wave:
	@$(MAKE) -s --no-print-directory repro CASE=pr_min VCD=$(BUILD)/repro/pr_min.vcd > /dev/null
	scripts/waveform.py $(BUILD)/repro/pr_min.vcd docs/img/bug05-miso-one-bit-late.png \
	  --window 6215ns:6395ns --signal dut_repro.pclk=PCLK --signal dut_repro.sclk=SCK \
	  --signal dut_repro.miso=MISO --signal '$(SRO).dout_s=dout_s' --signal '$(SRO).shift=shift' \
	  --signal '$(SRO).datao=datao' \
	  --title "BUG-05: received data is one bit late (PR = 2, CPOL = 0, CPHA = 0, slave sends 0x96)" \
	  --note "6246ns=The slave puts bit 6, a 0, on MISO after the falling edge of SCK" \
	  --note "6255ns=SCK rises and bit 6 is due. datao shifts in dout_s, which still holds bit 7, a 1" \
	  --note "6375ns=After eight bits datao is 0xCB instead of 0x96"

#> repro-check       run every case and compare with the results the bug entries quote
repro-check:
	@mkdir -p $(BUILD)
	@$(MAKE) -s --no-print-directory repro | grep '^  ' > $(BUILD)/repro-results.txt
	diff scripts/repro/expected.txt $(BUILD)/repro-results.txt
	@echo "repro-check: $$(wc -l < scripts/repro/expected.txt) results unchanged"

#> dut-check         verify dut/ against the hashes in dut/UPSTREAM.md
dut-check:
	scripts/vendor.sh --check dut

#> mutants           check the frozen mutants: hashes, clean apply, compile
mutants:
	@scripts/mutate.py --check
	@scripts/mutate.py --set mutants/set2 --check

# Without the bugNN tests: they fail when a documented bug disappears, which is not a check of the design.
# A vendor test uses one SPI mode per seed: seeds 1, 2 and 3 give the three modes it can run.
OWN_KILL    ?= $(filter-out hello% bug%,$(SUITE))
VENDOR_KILL ?= spi_pr_test:1-6 MOSI_stress_test:1-3 MISO_stress_test:1-3 MISO_MOSI_test:1-3 spi_rx_dis_test:1-3

#> killtable         run both testbenches on every mutant; writes killtable.json to RESULTS
killtable:
	@scripts/mutate.py --own $(OWN_KILL) --vendor $(VENDOR_KILL) --jobs $(JOBS) --json $(RESULTS)/killtable.json

#> killtable2        the same for the second set, mutants/set2; writes killtable2.json
killtable2:
	@scripts/mutate.py --set mutants/set2 --own $(OWN_KILL) --vendor $(VENDOR_KILL) --jobs $(JOBS) \
	  --json $(RESULTS)/killtable2.json

#> reach             which mutants of both sets the vendor stimulus can see; writes reach.json
reach:
	@scripts/reach.py --set mutants mutants/set2 --vendor $(VENDOR_KILL) --jobs $(JOBS) --json $(RESULTS)/reach.json

#> report            fill the result tables in README.md and docs/REPORT.md from results/
report:
	@scripts/report.py

#> site              build the results site in build/site/public
site:
	@scripts/site.py --out $(BUILD)/site/public

#> clean             remove build output
clean:
	rm -rf $(BUILD) obj_dir sim_build
	rm -f *.fst *.vcd coverage.dat

#> distclean         also remove the vendor-TB clones and venv
distclean: clean
	vendor_tb/run.sh --clean

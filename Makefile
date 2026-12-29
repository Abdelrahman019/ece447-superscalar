# ECE447 superscalar processor: one command per job. Needs python3 and iverilog;
# uses Verilator automatically when it is installed (about 200x faster).
RANDOM_TESTS ?= 200
PY = cd scripts && python3
.PHONY: all test bench tables coverage mutation waves figures lint clean
all: test bench tables
test:                 ## full self-checking regression
	$(PY) regress.py --random $(RANDOM_TESTS)
bench:                ## benchmark suite and parameter sweeps -> docs/results.*
	$(PY) bench.py
tables:               ## cycle-by-cycle tables of the two kernels -> docs/execution_tables.md
	$(PY) trace.py
	$(PY) sheet_model.py
coverage:             ## line and functional coverage (Verilator only)
	$(PY) coverage.py
mutation:             ## plant bugs and check that the tests notice
	$(PY) mutation.py
waves:                ## VCD files for GTKWave -> build/*.vcd
	$(PY) waves.py
figures: waves        ## report figures -> docs/figures (needs matplotlib)
	$(PY) figures.py
lint:
	verilator --lint-only -Wall -Wno-fatal --unroll-count 512 --unroll-stmts 100000 -Irtl --top-module superscalar_top rtl/*.v
clean:
	rm -rf build

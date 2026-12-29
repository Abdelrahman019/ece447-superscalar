# ECE447: dual-issue superscalar processor in Verilog

| Folder | Content |
|---|---|
| `rtl/` | Design. Start at `superscalar_top.v`; `POLICY` = 0 scalar, 1 A, 2 B, 3 C |
| `tb/` | Self-checking testbenches |
| `programs/mandatory`, `programs/directed` | Assembly programs |
| `scripts/` | Assembler, golden model, regression, benchmarks, figures |
| `docs/` | Results, logs, execution tables, figures, oral-discussion guide |

## Run
Needs Python 3 and Icarus Verilog (`iverilog`, `vvp` on the PATH). Verilator is optional and much faster.

    make test                    # full regression, 200 random programs
    make test RANDOM_TESTS=20    # short version for the demo
    make bench tables            # results in docs/
    make waves                   # build/*.vcd for GTKWave
    make figures                 # needs matplotlib

Without make (for example on Windows): `cd scripts`, then `python regress.py --random 20`.

## Course-sheet programs
`m1_dependency.s` is question 1 and `m2_renaming.s` question 2 of the Superscalar & VLIW Sheet; the register
mapping is explained at the top of each file. `make tables` also prints the schedules of the sheet's ideal machine.
`x1_matmul.s` and `x2_renaming_stress.s` are extra programs of our own.

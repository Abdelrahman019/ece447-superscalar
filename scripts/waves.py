#!/usr/bin/env python3
"""Dump waveforms (build/<program>_<policy>.vcd) with Icarus, for GTKWave and the report."""
import os, sys, sim
def dump(name, pol, **par):
    f = next(p for p in (f'{sim.ROOT}/programs/{d}/{name}.s' for d in ('mandatory', 'directed')) if os.path.exists(p))
    pre = sim.prepare(name, open(f).read())[0]; out = f'{sim.BUILD}/{name}_{"SABC"[pol]}.vcd'
    run = sim.build(tool='iverilog', POLICY=pol, **par)
    assert 'PASS errors=0' in sim.sh(run + [f'+prog={pre}', f'+vcd={out}']); return out
if __name__ == '__main__':
    for n in sys.argv[1:] or ['m1_dependency', 'm2_renaming', 'x2_renaming_stress', 'd07_mispredicts']:
        for p in (0, 1, 2, 3): print(dump(n, p))

#!/usr/bin/env python3
"""Full regression: FPU vectors, mandatory programs, directed tests, random programs.
   Every program runs on every configuration and is checked against the golden model."""
import argparse, collections, concurrent.futures as cf, glob, os, sys
import sim, fpu_vectors
from randprog import gen
CONFIGS = [dict(POLICY=0), dict(POLICY=1), dict(POLICY=2), dict(POLICY=3), dict(POLICY=3, RENAME_EN=0),
           dict(POLICY=3, WIN=4), dict(POLICY=3, N_ALU=1), dict(POLICY=2, N_ALU=4), dict(POLICY=3, RW=3, NPHYS=52),
           dict(POLICY=1, BTFN=0, N_ALU=1), dict(POLICY=3, BTFN=0, N_ALU=4, WIN=32)]
def files(d): return sorted(glob.glob(os.path.join(sim.ROOT, 'programs', d, '*.s')))
def main():
    ap = argparse.ArgumentParser(); ap.add_argument('--random', type=int, default=500); a = ap.parse_args()
    os.makedirs(sim.BUILD, exist_ok=True)
    n = fpu_vectors.write(f'{sim.BUILD}/fpu.vec')
    sim.sh(['iverilog', '-g2005-sv', '-o', f'{sim.BUILD}/fpu.vvp', f'{sim.ROOT}/tb/tb_fpu.v', f'{sim.ROOT}/rtl/fpu.v'])
    out = sim.sh(['vvp', '-n', f'{sim.BUILD}/fpu.vvp', f'+vec={sim.BUILD}/fpu.vec', f'+n={n}'])
    fpu_ok = 'PASS' in out; print(f"{'PASS' if fpu_ok else 'FAIL'}  FPU unit test, {n} vectors")
    for c in CONFIGS: sim.build(**c)
    jobs = [(os.path.basename(f)[:-2], open(f).read(), g) for g in ('mandatory', 'directed') for f in files(g)] + \
           [(f'rand{s}', gen(s), 'random') for s in range(a.random)]
    tot = collections.Counter(); bad = []
    def one(j):
        name, text, group = j
        pre, _, cnt, _ = sim.prepare(name, text)
        r = [sim.simulate(pre, **c) for c in CONFIGS]
        if group == 'random' and all(x[0] for x in r):
            for e in ('imem', 'dmem', 'regs', 'mem', 'meta'): os.remove(f'{pre}.{e}')
        return name, group, cnt, r
    with cf.ThreadPoolExecutor(os.cpu_count()) as ex:
        for name, group, cnt, r in ex.map(one, jobs):
            ok = [x[0] for x in r]; tot[group] += 1; tot[group+'_instr'] += cnt; tot['runs'] += len(ok)
            if group != 'random': print(f"{'PASS' if all(ok) else 'FAIL'}  {name:26s} {sum(ok)}/{len(ok)} configurations")
            for c, x in zip(CONFIGS, r):
                if not x[0]: bad.append(f'{name} {c}'); print('FAIL ', name, c); print(x[2][:600])
    print(f"random: {tot['random']} programs, {tot['random_instr']} golden-model instructions")
    print(f"TOTAL: {tot['runs']} program runs on {len(CONFIGS)} configurations, {len(bad)} failures ({sim.TOOL})")
    sys.exit(bool(bad) or not fpu_ok)
if __name__ == '__main__': main()

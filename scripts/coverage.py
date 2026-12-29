#!/usr/bin/env python3
"""Line coverage (Verilator) and functional coverage of the directed + mandatory programs."""
import collections, glob, json, os, re, sim
progs = sorted(glob.glob(f'{sim.ROOT}/programs/*/*.s')); dats = []; fc = collections.OrderedDict()
os.makedirs(f'{sim.BUILD}/cov', exist_ok=True)
for c in (dict(POLICY=0), dict(POLICY=1), dict(POLICY=2), dict(POLICY=3), dict(POLICY=3, RW=3, NPHYS=52),
          dict(POLICY=3, RENAME_EN=0), dict(POLICY=3, WIN=4), dict(POLICY=3, N_ALU=1), dict(POLICY=1, N_ALU=1)):
    cmd = sim.build(tool='verilator', coverage=True, **c)
    for f in progs:
        n = os.path.basename(f)[:-2]; pre = sim.prepare(n, open(f).read())[0]
        d = f"{sim.BUILD}/cov/{n}_{'_'.join(f'{k}{v}' for k, v in c.items())}.dat"; dats.append(d)
        out = sim.sh(cmd + [f'+prog={pre}', '+cover']); os.replace('coverage.dat', d)
        assert 'PASS' in out, (n, c)
        for k, v in re.findall(r'(\w+)=(\d+)', next((l for l in out.splitlines() if l.startswith('COVER')), '')): fc[k] = fc.get(k, 0) + int(v)
# the trace printers between `ifdef SIM and `endif are testbench code, not design
simonly = {}
for f in sim.RTL:
    t = open(f).read().split('\n'); simonly[os.path.basename(f)] = next((i+1 for i, l in enumerate(t) if '`ifdef SIM' in l), 10**9)
hit = collections.defaultdict(int)
for d in dats:
    for l in open(d, errors='replace'):
        m = re.match(r"C '(.*)' (\d+)$", l)
        if m:
            f = re.search(r'\x01f\x02([^\x01]+)', m[1]); ln = re.search(r'\x01l\x02(\d+)', m[1]); col = re.search(r'\x01n\x02(\d+)', m[1]); o = re.search(r'\x01o\x02([^\x01]+)', m[1])
            if '/rtl/' in f[1] and int(ln[1]) < simonly[os.path.basename(f[1])]: hit[os.path.basename(f[1]), int(ln[1]), col and col[1], o and o[1]] += int(m[2])
per = collections.defaultdict(lambda: [0, 0])
for (f, *_), n in hit.items(): per[f][1] += 1; per[f][0] += n > 0
for f, (a, b) in sorted(per.items()): print(f'{f:20s} {a}/{b} blocks')
A, B = (sum(v[i] for v in per.values()) for i in (0, 1)); print(f'total {A}/{B} = {100*A/B:.1f}%')
for k, n in hit.items():
    if not n: print('not hit:', k)
print('functional:', dict(fc))
json.dump(dict(blocks={f: v for f, v in per.items()}, functional=fc), open(f'{sim.BUILD}/coverage.json', 'w'))

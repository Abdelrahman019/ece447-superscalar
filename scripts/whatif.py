#!/usr/bin/env python3
"""What-if experiment: policy C when loads do not wait for older stores to issue. This is an
   upper bound for memory disambiguation, not a legal design: it only gives right results
   because the array programs never load an address that an older pending store writes."""
import json, os, sim
t = open(f'{sim.ROOT}/rtl/ooo_core.v').read(); a = '(w_age[y] < w_age[x])) w_ord[x] = 1;'; assert t.count(a) == 1
os.makedirs(f'{sim.BUILD}/mut', exist_ok=True); p = f'{sim.BUILD}/mut/whatif_ooo_core.v'; open(p, 'w').write(t.replace(a, a.replace('= 1;', '= 0;')))
run = sim.build(rtl=[p if x.endswith('/ooo_core.v') else x for x in sim.RTL], tag='whatif_', POLICY=3); R = {}
for n in ('m4_array_u1', 'm4_array_u2', 'm4_array_u4'):
    pre = sim.prepare(n, open(f'{sim.ROOT}/programs/mandatory/{n}.s').read())[0]; o = sim.sh(run + [f'+prog={pre}']); assert 'PASS errors=0' in o
    R[n] = int(o.split('cycles=')[1].split()[0]); print(n, R[n])
json.dump(R, open(f'{sim.ROOT}/docs/whatif.json', 'w'))

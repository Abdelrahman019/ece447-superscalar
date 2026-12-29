#!/usr/bin/env python3
"""Runs the benchmark suite and the parameter sweeps; writes docs/results.json and docs/results.csv"""
import csv, glob, json, os, sim
B = [('m1_dependency','Dependency test'), ('m2_renaming','Renaming test'), ('x2_renaming_stress','Renaming stress'), ('m3_bubble_sort','Bubble sort'),
     ('m4_array_u1','Array loop'), ('m4_array_u2','Array, unroll 2'), ('m4_array_u4','Array, unroll 4'), ('x1_matmul','Matrix multiply')]
P = {n: sim.prepare(n, open(f'{sim.ROOT}/programs/mandatory/{n}.s').read())[0] for n, _ in B}
def go(n, **c):
    ok, p, out = sim.simulate(P[n], **c); assert ok, (n, c, out)
    p['ipc'] = p['committed']/p['cycles']; p['cpi'] = 1/p['ipc']; return p
R = {'bench': dict(B), 'policy': {n: {str(k): go(n, POLICY=k) for k in range(4)} for n, _ in B}, 'sweep': {}}
S = R['sweep']
S['alu'] = {n: {f'{p}{a}': go(n, POLICY=k, N_ALU=a) for p, k in (('A',1),('B',2),('C',3)) for a in (1,2,4)} for n, _ in B}
S['win'] = {n: {str(w): go(n, POLICY=3, WIN=w) for w in (2,4,8,16,32)} for n, _ in B}
S['rob'] = {n: {str(1<<r): go(n, POLICY=3, RW=r, NPHYS=48+(1<<r)) for r in (3,4,5,6)} for n, _ in B}
S['btfn'] = {n: {str(b): {str(k): go(n, POLICY=k, BTFN=b) for k in range(4)} for b in (0,1)} for n, _ in B}
S['rename'] = {n: {str(r): go(n, POLICY=3, RENAME_EN=r) for r in (0,1)} for n, _ in B}
if __name__ == '__main__':
    json.dump(R, open(f'{sim.ROOT}/docs/results.json', 'w'), indent=1)
    keys = list(R['policy']['m3_bubble_sort']['0'])
    with open(f'{sim.ROOT}/docs/results.csv', 'w', newline='') as f:
        w = csv.writer(f); w.writerow(['benchmark', 'machine'] + keys)
        for n, _ in B:
            for k in range(4): w.writerow([n, sim.NAMES[k]] + [round(R['policy'][n][str(k)][x], 4) for x in keys])
    for n, t in B:
        s = R['policy'][n]['0']['cycles']
        print(f'{t:17s}', *[f"{k}: {R['policy'][n][str(k)]['cycles']:5d} cyc IPC {R['policy'][n][str(k)]['ipc']:.2f} x{s/R['policy'][n][str(k)]['cycles']:.2f} |" for k in range(4)])
    for sw in ('alu', 'win', 'rob', 'rename'):
        for n, t in B: print(sw, f'{t:17s}', {k: v['cycles'] for k, v in S[sw][n].items()})
    for n, t in B: print('btfn', f'{t:17s}', {b: [v['cycles'] for v in S['btfn'][n][b].values()] for b in '01'})
    for n, t in B:
        for k in range(4):
            p = R['policy'][n][str(k)]; print(t, k, {x: v for x, v in p.items() if x[:2] in ('z_','h_') or x in ('two','mispred','branches','alu0','alu1','fp','mem','issued','committed')})

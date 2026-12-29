#!/usr/bin/env python3
"""The ideal machine of the Superscalar & VLIW Sheet: every instruction takes one cycle and issue
   is limited only by dependencies and by the number of ALUs (no fetch limit, no issue-width limit).
   A result is usable in the next cycle. Without renaming, WAR and WAW also force a later cycle."""
import json, sim
from trace import kernel, deps
def schedule(ins, d, n_int, n_fp, in_order, renamed):
    pre = {j: [i for k, i, jj, _ in d if jj == j and (k == 'RAW' or not renamed)] for j in range(1, len(ins)+1)}
    cyc = {}; table = []; c = 0
    while len(cyc) < len(ins):
        c += 1; row = {'INT': [], 'FP': []}; now = []
        for j, t in enumerate(ins, 1):
            if j in cyc: continue
            u, cap = ('FP', n_fp) if t.split()[0] in ('fadd', 'fmul') else ('INT', n_int)
            if all(i in cyc for i in pre[j]) and len(row[u]) < cap: row[u].append(j); now.append(j)
            elif in_order: break
        for j in now: cyc[j] = c
        table.append(row)
    return table
R = {}
for name, runs in (('m1_dependency', [('in order', 2, 1, True, False), ('out of order', 2, 1, False, True)]),
                   ('m2_renaming', [('before renaming', 4, 0, False, False), ('after renaming', 4, 0, False, True)])):
    ins = [r['text'] for r in kernel(name, dict(POLICY=2))]; d = deps(ins)
    R[name] = {k: schedule(ins, d, *a) for k, *a in runs}
    for k, t in R[name].items(): print(name, k, len(t), 'cycles'); [print('  ', i+1, r) for i, r in enumerate(t)]
json.dump(R, open(f'{sim.ROOT}/docs/sheet_model.json', 'w'), indent=1)

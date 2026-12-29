#!/usr/bin/env python3
"""Cycle-by-cycle execution tables for the two course-sheet kernels and the extra renaming kernel (between the
   labels kernel: and kernel_end:) -> docs/execution_tables.md and docs/traces.json"""
import collections, json, re, sim
from asm import assemble
MACH = [('A', dict(POLICY=1)), ('B', dict(POLICY=2)), ('C, no renaming', dict(POLICY=3, RENAME_EN=0)), ('C', dict(POLICY=3))]
FU = {0: 'ALU', 1: 'MUL', 2: 'FP', 3: 'MEM'}

def deps(ins):
    """true and false dependencies: RAW from the last writer, WAR since the last write, WAW between consecutive writers"""
    out = []; last = {}; readers = collections.defaultdict(list)
    for j, t in enumerate(ins, 1):
        rd, *rs = re.findall(r'\b[xf]\d+\b', t)
        for s in dict.fromkeys(rs):
            if s in last: out.append(('RAW', last[s], j, s))
        for i in dict.fromkeys(readers[rd]): out.append(('WAR', i, j, rd))
        if rd in last: out.append(('WAW', last[rd], j, rd))
        for s in dict.fromkeys(rs): readers[s].append(j)
        last[rd] = j; readers[rd] = []
    return out

def kernel(name, par):
    text = open(f'{sim.ROOT}/programs/mandatory/{name}.s').read()
    pre, src, _, _ = sim.prepare(name, text); assemble(text)
    lo, hi = assemble.labels['kernel'], assemble.labels['kernel_end']
    tr = f'{sim.BUILD}/{name}.trace'; ok, perf, _ = sim.simulate(pre, trace=tr, **par); assert ok
    rows = {pc: dict(text=src[pc]) for pc in range(lo, hi, 4)}; rob = {}
    for l in open(tr):
        k, c, *a = l.split(); c = int(c)
        if par['POLICY'] == 3:
            if k == 'D':
                rob[a[0]] = pc = int(a[1], 16)
                if pc in rows: rows[pc].update(p1=int(a[2]), p2=int(a[3]), pd=int(a[4]), old=int(a[5]))
                continue
            pc = rob[a[0]]; a = a[1:]
        else: pc = int(a[0], 16); a = a[1:]
        if pc not in rows: continue
        if k == 'I': rows[pc].update(issue=c, fu=FU[int(a[0])] + (a[2] if a[0] == '0' else ''))
        if k == 'C': rows[pc]['done'] = c
        if k == 'T': rows[pc]['commit'] = c
    t0 = min(r['issue'] for r in rows.values())
    for r in rows.values():
        for x in ('issue', 'done', 'commit'):
            if x in r: r[x] -= t0 - 1
    return list(rows.values())

def main():
    R = {}; md = ['# Cycle-by-cycle execution tables', '', 'Cycle 1 is the issue cycle of the first kernel instruction. "Done" is the cycle in which the result is on the bypass bus.', '']
    for name in ('m1_dependency', 'm2_renaming', 'x2_renaming_stress'):
        R[name] = {'runs': {m: kernel(name, dict(p, N_ALU=4) if name == 'm2_renaming' else p) for m, p in MACH}}
        ins = [r['text'] for r in R[name]['runs']['A']]; R[name]['deps'] = deps(ins)
        md += [f'## {name}', '', '| # | Instruction | ' + ' | '.join(f'{m}: issue-done' for m, _ in MACH) + ' |', '|' + '---|'*(2+len(MACH))]
        for i, t in enumerate(ins):
            md.append(f'| I{i+1} | `{t}` | ' + ' | '.join(f"{R[name]['runs'][m][i]['issue']}-{R[name]['runs'][m][i]['done']} ({R[name]['runs'][m][i]['fu']})" for m, _ in MACH) + ' |')
        md.append('| | **last completion** | ' + ' | '.join(str(max(r['done'] for r in R[name]['runs'][m])) for m, _ in MACH) + ' |')
        md += ['', 'Dependencies: ' + '; '.join(f'{k} I{a}->I{b} ({r})' for k, a, b, r in R[name]['deps']), '']
    json.dump(R, open(f'{sim.ROOT}/docs/traces.json', 'w'), indent=1); open(f'{sim.ROOT}/docs/execution_tables.md', 'w').write('\n'.join(md))
    print('\n'.join(md))
if __name__ == '__main__': main()

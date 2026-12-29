#!/usr/bin/env python3
"""Every figure of the report, drawn from docs/results.json, docs/traces.json and the VCD files."""
import json, re, sim
from asm import assemble
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch
plt.rcParams.update({'font.family': ['Arial', 'Liberation Sans', 'DejaVu Sans'], 'font.size': 9, 'axes.spines.top': False, 'axes.spines.right': False,
    'axes.edgecolor': '#c2c2c2', 'axes.labelcolor': '#666666', 'xtick.color': '#666666', 'ytick.color': '#666666', 'text.color': '#191919',
    'axes.grid': True, 'axes.grid.axis': 'y', 'grid.color': '#e7e7e7', 'grid.linewidth': .7, 'axes.axisbelow': True, 'legend.frameon': False})
BLUE, ORANGE, AQUA, YELLOW, MAG = '#257de0', '#f47230', '#00b894', '#f2a600', '#ee7fac'; GREY = '#c2c2c2'
OUT = f'{sim.ROOT}/docs/figures/'
R = json.load(open(f'{sim.ROOT}/docs/results.json')); T = json.load(open(f'{sim.ROOT}/docs/traces.json'))
B = list(R['bench']); LAB = {'m1_dependency':'Dependency\ntest','m2_renaming':'Renaming\ntest','x2_renaming_stress':'Renaming\nstress','m3_bubble_sort':'Bubble\nsort','m4_array_u1':'Array\nloop',
     'm4_array_u2':'Array\nunroll 2','m4_array_u4':'Array\nunroll 4','x1_matmul':'Matrix\nmultiply'}
def save(f, n): f.savefig(OUT + n, dpi=220, bbox_inches='tight', facecolor='white'); plt.close(f)

def ipc():
    f, a = plt.subplots(figsize=(6.5, 3.1)); C = [GREY, BLUE, ORANGE, AQUA]; N = ['Scalar baseline', 'Policy A', 'Policy B', 'Policy C']
    for k in range(4):
        x = [i + (k-1.5)*.2 for i in range(len(B))]; y = [R['policy'][b][str(k)]['ipc'] for b in B]
        a.bar(x, y, .18, color=C[k], label=N[k])
        if k == 3:
            for i, v in zip(x, y): a.text(i, v+.02, f'{v:.2f}', ha='center', fontsize=7.5)
    a.set_xticks(range(len(B)), [LAB[b] for b in B], fontsize=7.8); a.set_ylabel('Instructions per cycle (IPC)'); a.tick_params(length=0)
    a.legend(ncol=4, loc='upper center', bbox_to_anchor=(.5, 1.15), fontsize=8, columnspacing=1.2); save(f, 'ipc.png')

def slots():
    """where the two issue slots of each cycle go"""
    f, ax = plt.subplots(1, 4, figsize=(6.5, 3.0), sharey=True)
    parts = [('Issued', None, BLUE), ('Data (RAW)', 'raw', ORANGE), ('Resource', 'res', AQUA), ('Ordering', 'order', YELLOW), ('Misprediction', 'branch', MAG), ('Front end empty', 'empty', GREY)]
    for a, b in zip(ax, ['m3_bubble_sort', 'm4_array_u1', 'm4_array_u4', 'x1_matmul']):
        for i, p in enumerate('ABC'):
            d = R['policy'][b][str(i+1)]; tot = 2*d['cycles']; bot = 0; chk = 0
            for n, k, c in parts:
                v = d['issued'] if k is None else 2*d['z_'+k] + d['h_'+k]; chk += v
                a.bar(i, 100*v/tot, .62, bottom=bot, color=c, edgecolor='white', linewidth=.4, label=n if i == 0 else None); bot += 100*v/tot
            assert chk + 2*d['z_false'] + d['h_false'] == tot, (b, p, chk, tot)
        a.set_xticks(range(3), 'ABC'); a.set_title(LAB[b].replace('\n', ' '), fontsize=9); a.tick_params(length=0)
    ax[0].set_ylabel('Share of issue slots (%)')
    h, l = ax[0].get_legend_handles_labels(); f.legend(h, l, ncol=6, loc='upper center', bbox_to_anchor=(.5, 1.06), fontsize=7.5, columnspacing=1, handlelength=1.2)
    f.tight_layout(); save(f, 'slots.png')

def sweeps():
    f, ax = plt.subplots(1, 2, figsize=(6.5, 2.8)); S = [('x1_matmul', BLUE, 'Matrix multiply'), ('m4_array_u4', ORANGE, 'Array, unroll 4'), ('m3_bubble_sort', AQUA, 'Bubble sort')]
    for a, key, xs, t in ((ax[0], 'win', ['2','4','8','16','32'], 'Instruction-window entries'), (ax[1], 'rob', ['8','16','32','64'], 'Reorder-buffer entries')):
        for b, c, n in S:
            y = [R['sweep'][key][b][x]['ipc'] for x in xs]; a.plot(range(len(xs)), y, '-o', color=c, lw=2, ms=5, label=n)
        a.set_xticks(range(len(xs)), xs); a.set_xlabel(t); a.set_ylim(0, 1.8); a.tick_params(length=0)
    ax[0].set_ylabel('IPC, policy C'); h, l = ax[0].get_legend_handles_labels(); f.legend(h, l, ncol=3, loc='upper center', bbox_to_anchor=(.5, 1.06), fontsize=8)
    f.tight_layout(); save(f, 'sweeps.png')

def gantt():
    runs = T['x2_renaming_stress']['runs']; f, ax = plt.subplots(2, 1, figsize=(6.5, 4.4), sharex=True)
    for a, (k, t) in zip(ax, (('C, no renaming', 'Out-of-order issue without renaming'), ('C', 'Out-of-order issue with renaming'))):
        rows = runs[k]; t += f": {max(r['done'] for r in rows)} cycles"
        for i, r in enumerate(rows):
            a.barh(i, r['done']-r['issue'], left=r['issue'], height=.6, color=ORANGE if r['fu'] == 'MUL' else BLUE)
        a.set_yticks(range(len(rows)), [f"I{i+1}  {r['text']}" for i, r in enumerate(rows)], fontsize=8); a.invert_yaxis(); a.set_title(t, fontsize=9, loc='left')
        last = max(r['done'] for x in runs.values() for r in x); a.set_xlim(1, last+.2); a.set_xticks(range(1, last+1)); a.grid(True, axis='x'); a.grid(False, axis='y'); a.tick_params(length=0)
    ax[1].set_xlabel('Cycle (bar runs from issue to result on the bypass bus)')
    f.legend([plt.Rectangle((0,0),1,1,color=BLUE), plt.Rectangle((0,0),1,1,color=ORANGE)], ['ALU operation', 'Multiply'], loc='upper right', ncol=2, fontsize=8, bbox_to_anchor=(.98, 1.0))
    f.tight_layout(); save(f, 'renaming_gantt.png')

# ---- block diagrams --------------------------------------------------------------
def box(a, x, y, w, h, t, c='#ffffff', e='#666666', fs=8, b=False):
    a.add_patch(FancyBboxPatch((x, y), w, h, boxstyle='round,pad=0,rounding_size=.06', fc=c, ec=e, lw=1)); a.text(x+w/2, y+h/2, t, ha='center', va='center', fontsize=fs, weight='bold' if b else 'normal')
def arr(a, *p, c='#444444', st='-|>', ls='-'):
    for q, r in zip(p[:-2], p[1:-1]): a.plot([q[0], r[0]], [q[1], r[1]], color=c, lw=1.1, ls=ls)
    a.annotate('', p[-1], p[-2], arrowprops=dict(arrowstyle=st, color=c, lw=1.1, shrinkA=0, shrinkB=0, ls=ls))
def stage(a, xs, y): 
    for x0, x1, t in xs:
        a.text((x0+x1)/2, y, t, ha='center', fontsize=8, color='#666666', weight='bold'); a.plot([x0, x1], [y-.1]*2, color=GREY, lw=1)
def canvas(w, h):
    f, a = plt.subplots(figsize=(6.5, 6.5*h/w)); a.set_xlim(0, w); a.set_ylim(0, h); a.axis('off'); f.subplots_adjust(0, 0, 1, 1); return f, a
SB, SO, SG = '#cce3fd', '#fde0d0', '#d2f3ea'
UN = [('ALU0 / branch', 1), ('ALU1', 1), ('Multiplier', 3), ('Load / store', 2), ('FP add / multiply', 4)]

def scalar_fig():
    f, a = canvas(12, 4.4); stage(a, [(.1,2,'IF'),(2.5,4.4,'ID'),(4.9,7.3,'EX'),(7.8,9.6,'MEM'),(10.1,11.9,'WB')], 4.1)
    box(a, .1, 2.2, 1.9, 1.2, 'PC, I-memory,\nstatic predictor', SB); box(a, 2.5, 2.2, 1.9, 1.2, 'Decoder,\nregister read', SB)
    box(a, 4.9, 2.2, 2.4, 1.2, 'ALU / branch (1)\nMUL (3)  FP (4)', SO); box(a, 7.8, 2.2, 1.8, 1.2, 'D-memory', SG); box(a, 10.1, 2.2, 1.8, 1.2, 'Register\nwrite', SG)
    for x, y in ((2,2.5),(4.4,4.9),(7.3,7.8),(9.6,10.1)): arr(a, (x,2.8), (y,2.8))
    arr(a, (8.1,2.2), (8.1,1.6), (6.5,1.6), (6.5,2.2), c=BLUE); arr(a, (10.9,2.2), (10.9,1.2), (6.0,1.2), (6.0,2.2), c=BLUE); a.text(8.4,.95,'forwarding MEM to EX and WB to EX', fontsize=7.5, color='#1b64be', va='center', ha='center')
    arr(a, (5.3,2.2), (5.3,.5), (1.0,.5), (1.0,2.2), c=ORANGE); a.text(3.1,.28,'redirect on misprediction', fontsize=7.5, color='#a8450f', ha='center', va='center')
    box(a, 2.6, 1.0, 1.7, .6, 'Load-use stall', '#ffffff', fs=7.2); arr(a, (3.45,1.6), (3.45,2.2)); save(f, 'scalar.png')

def units(a, x, w, y0=.8, dy=.82):
    ys = []
    for i, (n, l) in enumerate(UN):
        y = y0 + dy*(4-i); box(a, x, y, w, .6, f'{n}  ({l})', SO, fs=7.2); ys.append(y+.3)
    return ys
def inorder_fig():
    f, a = canvas(13, 6.3); stage(a, [(.1,1.9,'F'),(2.3,3.7,'D'),(4.1,8.0,'I'),(8.5,10.9,'E (latency)'),(11.4,12.9,'W')], 6.0)
    box(a, .1, 2.7, 1.8, 1.7, 'PC\nI-memory (2 words)\n2 static\npredictors', SB, fs=7.2); box(a, 2.3, 2.7, 1.4, 1.7, '2 decoders', SB); box(a, 4.1, 2.7, 1.1, 1.7, 'Queue\n8 uops', SB)
    box(a, 5.7, 3.75, 2.3, 1.55, 'Group check\nRAW  WAR  WAW\nresource, order (A)', '#ffffff', fs=7.2); box(a, 5.7, 1.9, 2.3, 1.3, 'Scoreboard:\n48 down-counters', '#ffffff', fs=7.2); box(a, 5.7, .7, 2.3, .8, 'Register files\n32 int + 16 FP', SG, fs=7.2)
    ys = units(a, 8.5, 2.4); box(a, 11.4, .8, 1.5, 3.9, 'Write-back\nregisters', SG)
    arr(a, (1.9,3.5), (2.3,3.5)); arr(a, (3.7,3.5), (4.1,3.5)); arr(a, (5.2,3.9), (5.7,3.9)); arr(a, (6.85,3.2), (6.85,3.75))
    a.plot([8.25,8.25], [ys[-1], ys[0]], color='#444444', lw=1.1); a.plot([8.0,8.25], [4.1,4.1], color='#444444', lw=1.1)
    for y in ys: arr(a, (8.25,y), (8.5,y)); arr(a, (10.9,y), (11.4,y))
    arr(a, (12.15,.8), (12.15,.3), (6.85,.3), (6.85,.7), c=BLUE); a.text(9.6,.08,'result buses: bypass into I, then register write', fontsize=7.5, color='#1b64be', ha='center', va='center')
    arr(a, (9.7,ys[0]+.3), (9.7,5.55), (1.0,5.55), (1.0,4.4), c=ORANGE); a.text(3.3,5.35,'redirect, flush queue, kill slot 1', fontsize=7.5, color='#a8450f', ha='center', va='center'); save(f, 'inorder.png')

def ooo_fig():
    f, a = canvas(13, 7.6); stage(a, [(.1,1.5,'F, D'),(2.0,4.3,'Rename / dispatch'),(4.8,8.0,'Issue'),(8.5,10.9,'E (latency)'),(11.4,12.9,'W')], 7.3)
    box(a, .1, 3.6, 1.4, 1.9, 'Same front\nend as\nA and B', SB, fs=7.2)
    box(a, 2.0, 5.0, 2.3, .95, 'Rename map (RAT)\n4 checkpoints', '#ffffff', fs=7.2); box(a, 2.0, 3.85, 2.3, .8, 'Free list', '#ffffff', fs=7.2); box(a, 2.0, 2.7, 2.3, .8, 'In-group RAW / WAW', '#ffffff', fs=7.2)
    box(a, 4.8, 4.5, 3.2, 1.45, 'Instruction window, 16 entries\nwakeup: operand-ready table\nselect: oldest first, up to 2', SB, fs=7.2); box(a, 4.8, 2.7, 3.2, .95, 'Physical register file\n80 entries', SG, fs=7.2)
    ys = units(a, 8.5, 2.4, y0=2.4, dy=.85); box(a, 11.4, 2.4, 1.5, 4.0, 'Write-back\nregisters', SG)
    box(a, 4.8, .75, 3.2, 1.05, 'Reorder buffer, 32 entries\nin-order commit, up to 2', SO, fs=7.2); box(a, 8.7, .75, 2.0, 1.05, 'Store queue\n8 entries', SO, fs=7.2); box(a, 11.4, .75, 1.5, 1.05, 'D-memory', SG, fs=7.2)
    arr(a, (1.5,4.6), (2.0,4.6)); arr(a, (4.3,5.25), (4.8,5.25)); arr(a, (6.4,4.5), (6.4,3.65)); arr(a, (3.15,2.7), (3.15,1.28), (4.8,1.28)); a.text(3.9,1.45,'allocate', fontsize=7, ha='center')
    a.plot([8.25,8.25], [ys[-1], ys[0]], color='#444444', lw=1.1); a.plot([8.0,8.25], [5.2,5.2], color='#444444', lw=1.1)
    for y in ys: arr(a, (8.25,y), (8.5,y)); arr(a, (10.9,y), (11.4,y))
    arr(a, (12.15,2.4), (12.15,2.1), (6.4,2.1), (6.4,2.7), c=BLUE); arr(a, (6.4,2.1), (6.4,1.8), c=BLUE); a.text(9.6,2.22,'results and completion', fontsize=7, color='#1b64be', ha='center', va='center')
    arr(a, (8.0,1.28), (8.7,1.28)); arr(a, (10.7,1.28), (11.4,1.28)); a.text(8.35,1.42,'commit', fontsize=7, ha='center')
    arr(a, (9.7,ys[0]+.3), (9.7,6.85), (.8,6.85), (.8,5.5), c=ORANGE); arr(a, (3.15,6.85), (3.15,5.95), c=ORANGE); a.text(6.4,6.62,'misprediction: redirect, restore map, squash younger entries', fontsize=7.5, color='#a8450f', ha='center', va='center')
    arr(a, (5.2,.75), (5.2,.3), (1.75,.3), (1.75,4.25), (2.0,4.25), ls='-'); a.text(3.4,.12,'free the old physical register at commit', fontsize=7, ha='center', va='center'); save(f, 'ooo.png')

# ---- waveforms from VCD ------------------------------------------------------------
def vcd(path, want):
    """want: {label: (hierarchical name, bit slice or None)} -> {label: [(time, int or None)]}"""
    ids = {}; scope = []; sig = {k: [] for k in want}; t = 0; inv = {}
    for l in open(path):
        l = l.strip()
        if l.startswith('$scope'): scope.append(l.split()[2])
        elif l.startswith('$upscope'): scope.pop()
        elif l.startswith('$var'):
            p = l.split(); n = '.'.join(scope[1:] + [p[4]])
            for k, (w, s) in want.items():
                if n == w: inv.setdefault(p[3], []).append((k, s))
        elif l.startswith('#'): t = int(l[1:])
        elif l and l[0] in '01xzb':
            v, i = (l[1:].split() if l[0] == 'b' else (l[0], l[1:]))
            for k, s in inv.get(i, []):
                b = v.rjust(s[2] if s else 1, '0'); b = b[len(b)-1-s[0]:len(b)-s[1]] if s else b
                sig[k].append((t, None if set(b) - set('01') else int(b, 2)))
    missing = [k for k in want if not sig[k]]; assert not missing, missing
    return sig
def wave(pol, name):
    c = 'dut.g_ooo.core' if pol == 'C' else 'dut.g_inorder.core'; pc = (103, 72, 104)
    s = [('s0', 'su0'), ('s1', 'su1')] if pol == 'C' else [('issue0', 'u0'), ('issue1', 'u1')]
    W = {'clk': ('clk', None), 'issue slot 0': (f'{c}.{s[0][0]}', None), '  PC': (f'{c}.{s[0][1]}', pc), 'issue slot 1': (f'{c}.{s[1][0]}', None), '  PC ': (f'{c}.{s[1][1]}', pc),
         'ALU0 result': (f'{c}.g_alu[0].u_alu.y', (31, 0, 32)), 'ALU1 result': (f'{c}.g_alu[1].u_alu.y', (31, 0, 32)), 'MUL result': (f'{c}.mul_y', (31, 0, 32))}
    if pol == 'C': W.update({'commit 0': (f'{c}.c0', None), 'commit 1': (f'{c}.c1', None)})
    S = vcd(f'{sim.BUILD}/x2_renaming_stress_{pol}.vcd', W); assemble(open(f'{sim.ROOT}/programs/mandatory/x2_renaming_stress.s').read()); base, end = assemble.labels['kernel'], assemble.labels['kernel_end']
    at = lambda k, t: next((v for x, v in reversed(S[k]) if x <= t), None)
    rises = [t for t, v in S['clk'] if v == 1]; mid = [r - 1000 for r in rises]          # sample just before each edge
    first = next(m for m in mid if (at('issue slot 0', m) and at('  PC', m) == base)); i0 = mid.index(first); n = 12
    f, a = plt.subplots(figsize=(6.5, .33*len(W)+.5)); a.axis('off'); a.set_xlim(-2.6, n+.1); a.set_ylim(-len(W)-.2, .9)
    for i in range(n): a.text(i+.5, .45, str(i+1), ha='center', fontsize=7.5, color='#666666'); a.plot([i, i], [.2, -len(W)], color='#e7e7e7', lw=.6, zorder=0)
    a.text(-.15, .45, 'cycle', ha='right', fontsize=7.5, color='#666666')
    for r, k in enumerate(W):
        y = -r-.85; a.text(-.15, y+.3, k.strip() if not k.startswith(' ') else 'PC', ha='right', va='center', fontsize=8)
        if k == 'clk':
            for i in range(n): a.plot([i, i, i+.5, i+.5, i+1], [y, y+.6, y+.6, y, y], color='#191919', lw=.9)
            continue
        vals = [at(k, mid[i0+i]) for i in range(n)]
        if W[k][1] is None:
            xs, ys = [], []
            for i, v in enumerate(vals): xs += [i, i+1]; ys += [y+.6*(v or 0)]*2
            a.plot(xs, ys, color=BLUE, lw=1.4); continue
        en = {'  PC': 'issue slot 0', '  PC ': 'issue slot 1'}.get(k)
        for i, v in enumerate(vals):
            ok = v is not None and (en is None or at(en, mid[i0+i]))
            a.add_patch(plt.Rectangle((i+.04, y), .92, .6, fc=SB if ok and en else '#ffffff', ec='#666666' if ok else GREY, lw=.8))
            if ok: a.text(i+.5, y+.3, (f'I{(v-base)//4+1}: {v:x}' if en and base <= v < end else f'{v:x}' if v < 1<<20 else f'..{v&0xffff:04x}'), ha='center', va='center', fontsize=7)
    save(f, name)
if __name__ == '__main__':
    ipc(); slots(); sweeps(); gantt(); scalar_fig(); inorder_fig(); ooo_fig(); wave('B', 'wave_B.png'); wave('C', 'wave_C.png')

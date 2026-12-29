#!/usr/bin/env python3
"""Does the regression notice real bugs? Plant one bug at a time in a copy of the RTL and
   check that at least one program fails."""
import glob, json, os, sim, fpu_vectors
from randprog import gen
M = [
 ('In-order: drop RAW check inside the issue group', 'inorder_core.v', 'wire raw1 = dep_raw |', 'wire raw1 =', 2),
 ('In-order: drop WAW check against pending writes', 'inorder_core.v', 'wire waw0  = u0[`U_WEN] & (l0 <= cnt[u0[`U_RD]]);', 'wire waw0  = 1\'b0;', 2),
 ('In-order: slot-1 partner of a mispredicted branch is not killed', 'inorder_core.v', 'wire   kill1      = mispredict & ~a_sl[0];', 'wire   kill1      = 1\'b0;', 2),
 ('In-order: two memory operations may pair', 'inorder_core.v', "(u0[`U_FU] == `FU_MEM & u1[`U_FU] == `FU_MEM) |", '', 2),
 ('OoO: slot 1 ignores the new mapping of slot 0', 'ooo_core.v', 'wire [PW-1:0] s11 = x_raw1 ? n0 :', 'wire [PW-1:0] s11 = 1\'b0 ? n0 :', 3),
 ('OoO: old physical register freed is wrong for in-group WAW', 'ooo_core.v', 'wire [PW-1:0] o1  = x_waw ? n0 :', 'wire [PW-1:0] o1  = 1\'b0 ? n0 :', 3),
 ('OoO: RAT not restored after a misprediction', 'ooo_core.v', 'rat[i] <= ck_map[r_ck[a_r[0]]][i*PW +: PW];', 'rat[i] <= rat[i];', 3),
 ('OoO: squashed instructions leak their physical registers', 'ooo_core.v', 'if (r_wen[i]) nfree[r_pd[i]] = 1;', '', 3),
 ('OoO: loads do not wait for older stores', 'ooo_core.v', '(w_age[y] < w_age[x])) w_ord[x] = 1;', '(w_age[y] < w_age[x])) w_ord[x] = 0;', 3),
 ('OoO: store queue forwards the oldest match, not the youngest', 'ooo_core.v', '(!hit || sa > best)', '(!hit || sa < best)', 3),
 ('OoO: wrong-path FP operations in the pipe are not squashed', 'ooo_core.v', 'f_v[i] <= f_v[i-1] & ~`SQ(f_r[i-1]);', 'f_v[i] <= f_v[i-1];', 3),
 ('OoO: two stores commit in one cycle', 'ooo_core.v', ' & ~(r_store[head] & r_store[h1]);', ';', 3),
 ('Scalar: no load-use stall', 'scalar_core.v', 'wire load_use = ifid_v &', "wire load_use = 1'b0 &", 0),
 ('FPU: sticky bit lost during alignment', 'fpu.v', '|shifted[27:0]}', "1'b0}", 2),
]
def main():
    progs = [(os.path.basename(f)[:-2], open(f).read()) for f in sorted(glob.glob(f'{sim.ROOT}/programs/*/*.s'))]
    rnd = [(f'mr{s}', gen(s)) for s in range(40)]; res = []
    d = f'{sim.BUILD}/mut'; os.makedirs(d, exist_ok=True)
    for k, (name, f, a, b, pol) in enumerate(M):
        t = open(f'{sim.ROOT}/rtl/{f}').read(); assert t.count(a) == 1, name
        p = f'{d}/m{k}_{f}'; open(p, 'w').write(t.replace(a, b))
        rtl = [p if x.endswith('/'+f) else x for x in sim.RTL]
        run = sim.build(rtl=rtl, tag=f'mut{k}_', POLICY=pol)
        fails = [[n for n, t in g if 'PASS errors=0' not in sim.sh(run + [f'+prog={sim.prepare(n, t)[0]}'])] for g in (progs, rnd)]
        unit = 0
        if f == 'fpu.v':
            n = fpu_vectors.write(f'{sim.BUILD}/fpu.vec')
            sim.sh(['iverilog', '-g2005-sv', '-o', f'{d}/fpu.vvp', f'{sim.ROOT}/tb/tb_fpu.v', p])
            unit = 'FAIL' in sim.sh(['vvp', '-n', f'{d}/fpu.vvp', f'+vec={sim.BUILD}/fpu.vec', f'+n={n}'])
            if unit: print('  (caught by the FPU unit test)')
        res.append((name, len(fails[0]), len(fails[1]), int(unit)))
        print('CAUGHT' if fails[0] or fails[1] or unit else 'MISSED', name, '| directed/mandatory:', len(fails[0]), fails[0][:4], '| random:', len(fails[1]), 'of 40', flush=True)
    json.dump(res, open(f'{sim.BUILD}/mutation.json', 'w'))
if __name__ == '__main__': main()

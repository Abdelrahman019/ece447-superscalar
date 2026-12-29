#!/usr/bin/env python3
"""Random legal program generator. Always terminates: loops use a reserved counter
   (x28/x29) and all other branches go forward. Few registers and a 24-word data area
   are used on purpose, so that RAW/WAR/WAW and store-to-load conflicts are frequent."""
import random
def gen(seed, blocks=14):
    r = random.Random(seed); L = [0]; out = []
    nreg = r.choice([4, 8, 15]); nf = r.choice([3, 6, 16])
    x = lambda: f'x{r.randint(0 if r.random()<.05 else 1, nreg)}'
    f = lambda: f'f{r.randrange(nf)}'
    m = lambda: f'{4*r.randrange(24)}(x20)'
    def lab(): L[0] += 1; return f'L{L[0]}'
    wt = r.choice([(5,1,3,2,1), (3,1,1,1,4), (2,1,5,4,1), (3,3,2,2,2)])
    def op():
        k = r.choices(['alu','mul','ld','st','fp'], wt)[0]
        if k == 'alu':
            c = r.random()
            if c < .5: return f"{r.choice(['add','sub','sll','slt','sltu','xor','srl','sra','or','and'])} {x()},{x()},{x()}"
            if c < .8: return f"{r.choice(['addi','slti','sltiu','xori','ori','andi'])} {x()},{x()},{r.randint(-2048,2047)}"
            if c < .93: return f"{r.choice(['slli','srli','srai'])} {x()},{x()},{r.randrange(32)}"
            return f'lui {x()},{r.randrange(1<<20)}'
        if k == 'mul': return f'mul {x()},{x()},{x()}'
        if k == 'ld': return f'lw {x()},{m()}' if r.random() < .6 else f'flw {f()},{m()}'
        if k == 'st': return f'sw {x()},{m()}' if r.random() < .6 else f'fsw {f()},{m()}'
        return f"{r.choice(['fadd','fmul'])} {f()},{f()},{f()}"
    def body(n, depth):
        for _ in range(n):
            c = r.random()
            if c < .70: out.append(op())
            elif c < .84:
                l = lab(); out.append(f"{r.choice(['beq','bne','blt','bge','bltu','bgeu'])} {x()},{x()},{l}")
                for _ in range(r.randint(0, 5)): out.append(op())
                out.append(f'{l}:')
            elif c < .88:
                l = lab(); out.append(f'jal {x()},{l}')
                for _ in range(r.randint(0, 3)): out.append(op())
                out.append(f'{l}:')
            elif c < .91:
                l = lab(); out.append(f'la x27,{l}'); out.append(f'jalr {x()},x27,0')
                for _ in range(r.randint(0, 3)): out.append(op())
                out.append(f'{l}:')
            elif depth < 2:
                l = lab(); c = f'x{28+depth}'; out.append(f'li {c},{r.randint(2, 6)}'); out.append(f'{l}:')
                body(r.randint(2, 6), depth+1); out.append(f'addi {c},{c},-1'); out.append(f'bnez {c},{l}')
    body(blocks * r.randint(2, 6), 0)
    # half plausible floats, half random words
    d = [r.choice(['0x%08x' % r.getrandbits(32), '0x%08x' % (r.getrandbits(1)<<31 | r.randint(120, 134)<<23 | r.getrandbits(23)),
         str(r.randint(-9, 9))]) for _ in range(24)]
    init = [f'li x{i},{r.choice([r.randint(-20,20), r.getrandbits(32)])}' for i in range(1, nreg+1)] + \
           [f'flw f{i},{4*r.randrange(24)}(x20)' for i in range(nf)]
    return '.data\nD: .word ' + ','.join(d) + '\n.text\nla x20,D\n' + '\n'.join(init + out) + '\nhalt\n'
if __name__ == '__main__':
    import sys; print(gen(int(sys.argv[1]) if len(sys.argv) > 1 else 0))

#!/usr/bin/env python3
"""Two-pass assembler for the project's RV32 subset.
   assemble(text) -> (instruction words, data words, {pc: source text})"""
import re, struct, sys

R = {'add':(0,0),'sub':(0,32),'sll':(1,0),'slt':(2,0),'sltu':(3,0),'xor':(4,0),'srl':(5,0),
     'sra':(5,32),'or':(6,0),'and':(7,0),'mul':(0,1)}
I = {'addi':0,'slti':2,'sltiu':3,'xori':4,'ori':6,'andi':7}
SH = {'slli':(1,0),'srli':(5,0),'srai':(5,32)}
B = {'beq':0,'bne':1,'blt':4,'bge':5,'bltu':6,'bgeu':7}

def reg(t, kind='x'):
    m = re.fullmatch(r'([xf])(\d+)', t)
    if not m or m[1] != kind or int(m[2]) > (31 if kind == 'x' else 15):
        raise ValueError(f'bad {kind}-register {t!r}')
    return int(m[2])

def fits(v, bits, what):
    if not -(1 << bits-1) <= v < (1 << bits-1): raise ValueError(f'{what} {v} out of range')
    return v

def hi_lo(v):
    v &= 0xffffffff
    lo = ((v & 0xfff) ^ 0x800) - 0x800
    return ((v - lo) >> 12) & 0xfffff, lo

def expand(op, a):
    """pseudo-instructions -> list of real ones"""
    if op == 'nop':  return [('addi', ['x0','x0','0'])]
    if op == 'mv':   return [('addi', [a[0], a[1], '0'])]
    if op == 'li':
        v = int(a[1], 0)
        if -2048 <= v < 2048: return [('addi', [a[0], 'x0', str(v)])]
        h, l = hi_lo(v); return [('lui', [a[0], str(h)]), ('addi', [a[0], a[0], str(l)])]
    if op == 'la':   return [('lui', [a[0], '%hi:'+a[1]]), ('addi', [a[0], a[0], '%lo:'+a[1]])]
    if op == 'j':    return [('jal', ['x0', a[0]])]
    if op == 'jr':   return [('jalr', ['x0', a[0], '0'])]
    if op == 'beqz': return [('beq', [a[0], 'x0', a[1]])]
    if op == 'bnez': return [('bne', [a[0], 'x0', a[1]])]
    if op == 'bgez': return [('bge', [a[0], 'x0', a[1]])]
    if op == 'bgt':  return [('blt', [a[1], a[0], a[2]])]
    if op == 'ble':  return [('bge', [a[1], a[0], a[2]])]
    return [(op, a)]

def assemble(text):
    ins, data, lab, src, sec = [], [], {}, {}, 'text'
    for n, line in enumerate(text.splitlines(), 1):
        line = re.split(r'[#;]', line)[0].strip()
        while (m := re.match(r'(\w+):\s*', line)):
            lab[m[1]] = 4 * (len(ins) if sec == 'text' else len(data)); line = line[m.end():]
        if not line: continue
        op, _, rest = line.partition(' ')
        a = [x.strip() for x in rest.split(',')] if rest.strip() else []
        if op in ('.text', '.data'): sec = op[1:]
        elif op == '.word':  data += [int(x, 0) & 0xffffffff for x in a]
        elif op == '.float': data += [struct.unpack('<I', struct.pack('<f', float(x)))[0] for x in a]
        elif op == '.space': data += [0] * (int(a[0], 0) // 4)
        else:
            for o, b in expand(op.lower(), a):
                src[4*len(ins)] = ' '.join(line.split()); ins.append((o, b, n))
    assemble.labels = lab
    words = []
    for k, (op, a, n) in enumerate(ins):
        try: words.append(encode(op, a, 4*k, lab))
        except Exception as e: raise SystemExit(f'line {n}: {op} {a}: {e}')
    return words, data, src

def encode(op, a, pc, lab):
    def val(t):
        if t.startswith('%hi:'): return hi_lo(lab[t[4:]])[0]
        if t.startswith('%lo:'): return hi_lo(lab[t[4:]])[1]
        return int(t, 0)
    def off(t): return lab[t] - pc if t in lab else int(t, 0)
    def mem(t):
        m = re.fullmatch(r'(-?\w+)\((x\d+)\)', t); return fits(int(m[1], 0), 12, 'offset') & 0xfff, reg(m[2])
    if op in R:
        f3, f7 = R[op]; return f7<<25 | reg(a[2])<<20 | reg(a[1])<<15 | f3<<12 | reg(a[0])<<7 | 0x33
    if op in I:
        return (fits(val(a[2]),12,'immediate')&0xfff)<<20 | reg(a[1])<<15 | I[op]<<12 | reg(a[0])<<7 | 0x13
    if op in SH:
        f3, f7 = SH[op]; return f7<<25 | (int(a[2],0)&31)<<20 | reg(a[1])<<15 | f3<<12 | reg(a[0])<<7 | 0x13
    if op == 'lui': return (val(a[1])&0xfffff)<<12 | reg(a[0])<<7 | 0x37
    if op in ('lw','flw'):
        o, b = mem(a[1]); fp = op == 'flw'
        return o<<20 | b<<15 | 2<<12 | reg(a[0], 'f' if fp else 'x')<<7 | (0x07 if fp else 0x03)
    if op in ('sw','fsw'):
        o, b = mem(a[1]); fp = op == 'fsw'
        return (o>>5)<<25 | reg(a[0], 'f' if fp else 'x')<<20 | b<<15 | 2<<12 | (o&31)<<7 | (0x27 if fp else 0x23)
    if op in ('fadd','fmul'):
        return (8 if op == 'fmul' else 0)<<25 | reg(a[2],'f')<<20 | reg(a[1],'f')<<15 | reg(a[0],'f')<<7 | 0x53
    if op in B:
        o = fits(off(a[2]), 13, 'branch') & 0x1fff
        return (o>>12)<<31 | (o>>5&63)<<25 | reg(a[1])<<20 | reg(a[0])<<15 | B[op]<<12 | (o>>1&15)<<8 | (o>>11&1)<<7 | 0x63
    if op == 'jal':
        o = fits(off(a[1]), 21, 'jump') & 0x1fffff
        return (o>>20)<<31 | (o>>1&0x3ff)<<21 | (o>>11&1)<<20 | (o>>12&0xff)<<12 | reg(a[0])<<7 | 0x6f
    if op == 'jalr': return (fits(int(a[2],0),12,'offset')&0xfff)<<20 | reg(a[1])<<15 | reg(a[0])<<7 | 0x67
    if op == '.insn': return int(a[0], 0) & 0xffffffff      # raw word, for illegal-opcode tests
    if op == 'halt': return 0x00100073
    raise ValueError('unknown instruction')

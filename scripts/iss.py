#!/usr/bin/env python3
"""Golden reference model: a sequential instruction-set simulator that decodes the
   machine code itself, independently of the Verilog."""
import struct, math
M = 0xffffffff
def s32(v): v &= M; return v - (1 << 32) if v >> 31 else v
def sx(v, b): return v - (1 << b) if v >> (b-1) & 1 else v

QNAN = 0x7fc00000
def f2d(w):
    if (w >> 23 & 255) == 0: w &= 0x80000000          # flush subnormal input
    return struct.unpack('<f', struct.pack('<I', w))[0]
def round32(d):
    """double -> single, nearest even, subnormal results flushed to signed zero"""
    if math.isnan(d): return QNAN
    sign = 0x80000000 if math.copysign(1, d) < 0 else 0
    if math.isinf(d): return sign | 0x7f800000
    if d != 0 and abs(d) < 2.0**-100:                 # round with unbounded exponent range
        r = struct.unpack('<f', struct.pack('<f', d * 2.0**100))[0]
        if abs(r) < 2.0**-26: return sign
        d = r * 2.0**-100
    try: return struct.unpack('<I', struct.pack('<f', d))[0]
    except OverflowError: return sign | 0x7f800000
# A double holds any single*single product exactly, and rounding a double sum to single
# is the correctly rounded single sum because 53 >= 2*24 + 2.
def fadd(a, b): return round32(f2d(a) + f2d(b))
def fmul(a, b): return round32(f2d(a) * f2d(b))

class Limit(Exception): pass

def run(words, data, memw=4096, limit=200000):
    """returns registers (48), memory, dynamic instruction count (HALT excluded), list of PCs"""
    r = [0]*48; mem = data + [0]*(memw-len(data)); pc = n = 0; path = []
    while True:
        i = words[pc>>2] if (pc>>2) < len(words) else 0x13
        op, rd, f3, a, b, f7 = i&127, i>>7&31, i>>12&7, i>>15&31, i>>20&31, i>>25
        if op == 0x73: return r, mem, n, path
        n += 1; path.append(pc); nx = pc+4; w = None
        if n > limit: raise Limit
        if op in (0x33, 0x13):
            x = r[a]; y = r[b] if op == 0x33 else sx(i>>20, 12) & M; sh = y & 31
            if op == 0x33 and f7 == 1: w = x*y
            elif f3 == 0: w = x-y if (op == 0x33 and f7 == 32) else x+y
            elif f3 == 1: w = x << sh
            elif f3 == 2: w = int(s32(x) < s32(y))
            elif f3 == 3: w = int(x < y)
            elif f3 == 4: w = x ^ y
            elif f3 == 5: w = s32(x) >> sh if f7 == 32 else x >> sh
            elif f3 == 6: w = x | y
            else: w = x & y
        elif op == 0x37: w = i & 0xfffff000
        elif op in (0x03, 0x07):
            w = mem[(r[a]+sx(i>>20, 12) >> 2) % memw]
            if op == 7: rd = 32 + (rd & 15)
        elif op in (0x23, 0x27):
            mem[(r[a]+sx(f7<<5 | rd, 12) >> 2) % memw] = r[b] if op == 0x23 else r[32+(b&15)]
        elif op == 0x53:
            w = (fmul if f7 == 8 else fadd)(r[32+(a&15)], r[32+(b&15)]); rd = 32 + (rd & 15)
        elif op == 0x63:
            x, y = r[a], r[b]
            t = [x == y, x != y, 0, 0, s32(x) < s32(y), s32(x) >= s32(y), x < y, x >= y][f3]
            if t: nx = pc + sx((i>>31)<<12 | (i>>7&1)<<11 | (f7&63)<<5 | (i>>8&15)<<1, 13)
        elif op == 0x6f:
            w = pc+4; nx = pc + sx((i>>31)<<20 | (i>>12&255)<<12 | (i>>20&1)<<11 | (i>>21&1023)<<1, 21)
        elif op == 0x67: w = pc+4; nx = (r[a] + sx(i>>20, 12)) & 0xfffffffe
        if w is not None and rd: r[rd] = w & M
        pc = nx & M

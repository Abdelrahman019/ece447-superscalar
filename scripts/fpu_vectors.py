#!/usr/bin/env python3
"""Operand pairs for tb_fpu.v: every pair of special values, then random and near-cancelling pairs."""
import random
from iss import fadd, fmul
SP = [0, 0x80000000, 1, 0x807fffff, 0x00800000, 0x80800000, 0x3f800000, 0xbf800000, 0x3f800001, 0x33800000,
      0x34000000, 0x7f7fffff, 0xff7fffff, 0x7f800000, 0xff800000, 0x7fc00000, 0x7f800001, 0x4b800000, 0x40490fdb, 0x1fffffff, 0x20000000]
def write(path, n=60000, seed=1):
    r = random.Random(seed); P = [(a, b) for a in SP for b in SP]
    while len(P) < n//2:
        k = r.random(); a = r.getrandbits(32)
        if k < .3: b = r.getrandbits(32)
        elif k < .7: b = (a ^ (r.getrandbits(1) << 31)) + (r.randint(-3, 3) << 23) + r.randint(-64, 64) & 0xffffffff
        elif k < .85: b = (r.getrandbits(1) << 31 | max(0, min(255, (a >> 23 & 255) + r.randint(-28, 28))) << 23 | r.getrandbits(23))
        else: b = (r.getrandbits(1) << 31 | max(0, min(254, 127 - (a >> 23 & 255) + r.choice([0, 127]) + r.randint(-2, 2))) << 23 | r.getrandbits(23))
        P.append((a, b))
    with open(path, 'w') as f:
        for a, b in P:
            f.write(f'{0:08x}{a:08x}{b:08x}{fadd(a,b):08x}\n{1:08x}{a:08x}{b:08x}{fmul(a,b):08x}\n')
    return 2 * len(P)

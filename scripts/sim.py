#!/usr/bin/env python3
"""Build and run helpers shared by the regression, benchmark and trace scripts."""
import os, re, shutil, subprocess
from asm import assemble
from iss import run as iss_run
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, 'build')
RTL = [os.path.join(ROOT, 'rtl', f) for f in ('superscalar_top.v','scalar_core.v','inorder_core.v','ooo_core.v',
       'frontend.v','predictor.v','decoder.v','alu.v','mul_pipe.v','fpu.v','memories.v')]
NAMES = {0:'Scalar', 1:'Policy A', 2:'Policy B', 3:'Policy C'}

def sh(cmd):
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode: raise SystemExit(' '.join(cmd) + '\n' + p.stdout + p.stderr)
    return p.stdout + p.stderr

# Verilator is about 200x faster; Icarus is the fallback. Force one with SIMULATOR=iverilog|verilator
TOOL = os.environ.get('SIMULATOR') or ('verilator' if shutil.which('verilator') else 'iverilog')

def build(tool=None, coverage=False, rtl=None, tag='', **par):
    """compile the testbench for one parameter set (cached in build/) and return the run command"""
    tool = tool or TOOL; rtl = rtl or RTL
    os.makedirs(BUILD, exist_ok=True)
    name = 'tb_' + tag + '_'.join(f'{k}{v}' for k, v in sorted(par.items())) + ('_cov' if coverage else '')
    src = [f'{ROOT}/tb/tb_cpu.v'] + rtl
    if tool == 'iverilog':
        out = os.path.join(BUILD, name + '.vvp'); run = ['vvp', '-n', out]
        cmd = ['iverilog', '-g2005-sv', '-DSIM', '-I', f'{ROOT}/rtl', '-s', 'tb_cpu', '-o', out] + \
              [f'-Ptb_cpu.{k}={v}' for k, v in par.items()] + src
    else:
        d = os.path.join(BUILD, name + '.vlt'); out = os.path.join(d, 'Vtb_cpu'); run = [out]
        cmd = ['verilator', '--cc' if coverage else '--binary', '--timing', '-j', '2', '-O3', '--unroll-count', '512', '--unroll-stmts', '100000',
               '-Wno-fatal', '-Wno-lint', '-DSIM', f'-I{ROOT}/rtl', '--top-module', 'tb_cpu', '--Mdir', d] + \
              (['--coverage-line', '--exe', f'{ROOT}/scripts/cov_main.cpp', '--build'] if coverage else []) + [f'-G{k}={v}' for k, v in par.items()] + src
    if not os.path.exists(out) or os.path.getmtime(out) < max(map(os.path.getmtime, src + [f'{ROOT}/rtl/defines.vh'])):
        sh(cmd)
    return run

def prepare(name, text):
    """assemble, run the golden model, write the files the testbench reads"""
    words, data, src = assemble(text)
    regs, mem, n, path = iss_run(words, list(data))
    pre = os.path.join(BUILD, name); os.makedirs(BUILD, exist_ok=True)
    for ext, v in (('imem', words), ('dmem', data or [0]), ('regs', regs), ('mem', mem), ('meta', [n])):
        with open(f'{pre}.{ext}', 'w') as f: f.write('\n'.join(f'{x:08x}' for x in v) + '\n')
    return pre, src, n, path

def simulate(pre, trace=None, vcd=None, extra=(), **par):
    cmd = build(**par) + [f'+prog={pre}', *extra]
    if trace: cmd.append(f'+trace={trace}')
    if vcd: cmd.append(f'+vcd={vcd}')
    out = sh(cmd)
    perf = {k: int(v) for k, v in re.findall(r'(\w+)=(\d+)', next((l for l in out.splitlines() if l.startswith('PERF')), ''))}
    return ('PASS errors=0' in out), perf, out

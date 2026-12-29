# Oral discussion guide
Every member may be asked about any part. Read the file named in each answer, not only the answer.

**Trace one instruction through each core.** Scalar: IF ID EX MEM WB (`scalar_core.v`). A/B: fetch, decode, queue, issue, execute, write-back (`frontend.v`, `inorder_core.v`). C: fetch, decode, rename/dispatch, window, issue, execute, write-back, commit (`ooo_core.v`).

**Where are RAW, WAR and WAW detected?** `inorder_core.v`: `raw0/waw0` against instructions in flight, `dep_raw/dep_waw/dep_war` inside the pair. `ooo_core.v`: `x_raw1`, `x_raw2`, `x_waw` during renaming.

**Why does WAR not block in-order issue?** Both slots read their operands at issue; writes come later.

**What is the only difference between A and B?** `ord0` and `ord1`: under A an instruction may not finish before an older one.

**How does a waiting instruction know its operand is ready?** Latencies are fixed. A counter per register reaches zero in the cycle the result is on the bypass bus (`cnt` in A/B, `pwait` and `pcnt` in C).

**Why free the old physical register at commit, not earlier?** Until then an older instruction may still read it, or a misprediction may restore it.

**What happens on a misprediction in C?** Restore the rename map from the branch checkpoint, squash younger ROB, window, store-queue and pipeline entries, return their physical registers, refetch. Four empty issue cycles.

**Why does a load wait for older stores?** Their addresses are unknown until they issue. This is safe but slow: it limits the array loop.

**Why do 4 ALUs not help?** Only two instructions issue per cycle.

**Why is C without renaming slower than B on the renaming stress program?** In-order pairs can issue a WAR pair together; the window makes the writer wait a cycle.

**Likely live changes, and where**
- FP latency: `LAT_FP` in `defines.vh` and the pipeline depth in `fpu.v` and both cores must match.
- Predictor: `predictor.v`. Always-not-taken is `BTFN = 0`.
- Window, ROB, ALU count: parameters `WIN`, `RW` (log2 of ROB size), `N_ALU`.
- New ALU instruction: `defines.vh`, `decoder.v`, `alu.v`, then `asm.py` and `iss.py`.

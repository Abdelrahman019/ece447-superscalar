# Cycle-by-cycle execution tables

Cycle 1 is the issue cycle of the first kernel instruction. "Done" is the cycle in which the result is on the bypass bus.

## m1_dependency

| # | Instruction | A: issue-done | B: issue-done | C, no renaming: issue-done | C: issue-done |
|---|---|---|---|---|---|
| I1 | `add x4,x4,x7` | 1-2 (ALU1) | 1-2 (ALU0) | 1-2 (ALU0) | 1-2 (ALU0) |
| I2 | `fadd f5,f14,f11` | 2-6 (FP) | 1-5 (FP) | 1-5 (FP) | 1-5 (FP) |
| I3 | `slli x2,x4,1` | 5-6 (ALU0) | 2-3 (ALU0) | 2-3 (ALU0) | 2-3 (ALU0) |
| I4 | `addi x30,x2,-3` | 6-7 (ALU0) | 3-4 (ALU0) | 3-4 (ALU0) | 3-4 (ALU0) |
| I5 | `fadd f10,f5,f7` | 6-10 (FP) | 5-9 (FP) | 5-9 (FP) | 5-9 (FP) |
| I6 | `addi x3,x4,-5` | 9-10 (ALU0) | 5-6 (ALU0) | 2-3 (ALU1) | 2-3 (ALU1) |
| I7 | `add x15,x3,x1` | 10-11 (ALU0) | 6-7 (ALU0) | 3-4 (ALU1) | 3-4 (ALU1) |
| I8 | `fmul f12,f10,f5` | 10-14 (FP) | 9-13 (FP) | 9-13 (FP) | 9-13 (FP) |
| I9 | `add x16,x15,x9` | 13-14 (ALU0) | 9-10 (ALU0) | 4-5 (ALU0) | 4-5 (ALU0) |
| I10 | `add x6,x16,x9` | 14-15 (ALU0) | 10-11 (ALU0) | 5-6 (ALU0) | 5-6 (ALU0) |
| I11 | `addi x8,x14,8` | 14-15 (ALU1) | 10-11 (ALU1) | 6-7 (ALU0) | 6-7 (ALU0) |
| I12 | `addi x20,x8,-1` | 15-16 (ALU0) | 11-12 (ALU0) | 7-8 (ALU0) | 7-8 (ALU0) |
| | **last completion** | 16 | 13 | 13 | 13 |

Dependencies: RAW I1->I3 (x4); RAW I3->I4 (x2); RAW I2->I5 (f5); RAW I1->I6 (x4); RAW I6->I7 (x3); RAW I5->I8 (f10); RAW I2->I8 (f5); RAW I7->I9 (x15); RAW I9->I10 (x16); RAW I11->I12 (x8)

## m2_renaming

| # | Instruction | A: issue-done | B: issue-done | C, no renaming: issue-done | C: issue-done |
|---|---|---|---|---|---|
| I1 | `addi x5,x1,3` | 1-2 (ALU0) | 1-2 (ALU0) | 1-2 (ALU0) | 1-2 (ALU0) |
| I2 | `addi x7,x5,1` | 2-3 (ALU0) | 2-3 (ALU0) | 2-3 (ALU0) | 2-3 (ALU0) |
| I3 | `add x8,x30,x7` | 3-4 (ALU0) | 3-4 (ALU0) | 3-4 (ALU0) | 3-4 (ALU0) |
| I4 | `slli x7,x3,1` | 3-4 (ALU1) | 3-4 (ALU1) | 4-5 (ALU0) | 2-3 (ALU1) |
| I5 | `addi x11,x1,7` | 4-5 (ALU0) | 4-5 (ALU0) | 3-4 (ALU1) | 3-4 (ALU1) |
| I6 | `add x12,x11,x10` | 5-6 (ALU0) | 5-6 (ALU0) | 4-5 (ALU1) | 4-5 (ALU0) |
| I7 | `add x6,x12,x7` | 6-7 (ALU0) | 6-7 (ALU0) | 5-6 (ALU0) | 5-6 (ALU0) |
| I8 | `addi x30,x2,66` | 6-7 (ALU1) | 6-7 (ALU1) | 5-6 (ALU1) | 4-5 (ALU1) |
| | **last completion** | 7 | 7 | 6 | 6 |

Dependencies: RAW I1->I2 (x5); RAW I2->I3 (x7); WAR I3->I4 (x7); WAW I2->I4 (x7); RAW I5->I6 (x11); RAW I6->I7 (x12); RAW I4->I7 (x7); WAR I3->I8 (x30)

## x2_renaming_stress

| # | Instruction | A: issue-done | B: issue-done | C, no renaming: issue-done | C: issue-done |
|---|---|---|---|---|---|
| I1 | `mul x1,x2,x3` | 1-4 (MUL) | 1-4 (MUL) | 1-4 (MUL) | 1-4 (MUL) |
| I2 | `add x4,x1,x5` | 4-5 (ALU0) | 4-5 (ALU0) | 4-5 (ALU0) | 4-5 (ALU0) |
| I3 | `add x1,x6,x7` | 4-5 (ALU1) | 4-5 (ALU1) | 5-6 (ALU0) | 2-3 (ALU0) |
| I4 | `sub x8,x1,x5` | 5-6 (ALU1) | 5-6 (ALU1) | 6-7 (ALU0) | 3-4 (ALU1) |
| I5 | `mul x1,x9,x2` | 5-8 (MUL) | 5-8 (MUL) | 7-10 (MUL) | 3-6 (MUL) |
| I6 | `add x4,x1,x6` | 8-9 (ALU0) | 8-9 (ALU0) | 10-11 (ALU0) | 6-7 (ALU0) |
| I7 | `add x1,x5,x7` | 8-9 (ALU1) | 8-9 (ALU1) | 11-12 (ALU0) | 4-5 (ALU1) |
| I8 | `xor x10,x1,x3` | 9-10 (ALU0) | 9-10 (ALU0) | 12-13 (ALU0) | 5-6 (ALU0) |
| | **last completion** | 10 | 10 | 13 | 7 |

Dependencies: RAW I1->I2 (x1); WAR I2->I3 (x1); WAW I1->I3 (x1); RAW I3->I4 (x1); WAR I4->I5 (x1); WAW I3->I5 (x1); RAW I5->I6 (x1); WAW I2->I6 (x4); WAR I6->I7 (x1); WAW I5->I7 (x1); RAW I7->I8 (x1)

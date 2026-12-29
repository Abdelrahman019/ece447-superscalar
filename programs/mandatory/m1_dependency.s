# Superscalar & VLIW Sheet, question 1: 12 instructions, mixed integer and FP.
# Mapping: integer Rn -> xn, FP Rn -> fn. R7 and R14 are read by both kinds of
# operation and never written, so each has a copy in both files. R0 is written, so it
# becomes x30 (x0 is hard-wired to zero). R2 = R4 * 2 is a shift: one cycle, as in the sheet.
.data
F: .float 1.5,2.25,0.5
.text
la x21,F
flw f14,0(x21)
flw f11,4(x21)
flw f7,8(x21)
li x4,4
li x7,7
li x1,1
li x9,9
li x14,14
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
kernel:
add  x4,x4,x7
fadd f5,f14,f11
slli x2,x4,1
addi x30,x2,-3
fadd f10,f5,f7
addi x3,x4,-5
add  x15,x3,x1
fmul f12,f10,f5
add  x16,x15,x9
add  x6,x16,x9
addi x8,x14,8
addi x20,x8,-1
kernel_end:
halt

# Superscalar & VLIW Sheet, question 2: 8 integer instructions, four integer ALUs.
# Mapping: Rn -> xn, except R0 -> x30 (x0 is hard-wired to zero). R7 = R3 * 2 is a shift.
li x1,1
li x2,2
li x3,3
li x10,10
li x30,100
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
nop
kernel:
addi x5,x1,3
addi x7,x5,1
add  x8,x30,x7
slli x7,x3,1
addi x11,x1,7
add  x12,x11,x10
add  x6,x12,x7
addi x30,x2,66
kernel_end:
halt

# Wrong-path writes, stores and a HALT behind mispredicted branches must have no effect
.data
D: .word 1,2,3,4
.text
la x20,D
li x1,1
nop
beq x1,x1,A
sw x1,0(x20)
A: nop
nop
bne x1,x0,B
li x1,77
sw x1,4(x20)
B: mul x2,x1,x1
beq x2,x1,C
halt
C: lw x3,0(x20)
bne x3,x0,E
mul x3,x3,x0
flw f1,4(x20)
halt
E: add x4,x3,x1
halt

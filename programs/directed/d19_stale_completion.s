# A slow wrong-path FMUL finishes after its ROB entry was reused by a waiting store
.data
D: .word 1,2,3,4,5,6,7,8
.text
la x20,D
li x1,3
li x2,1
li x9,2
nop
nop
nop
nop
nop
nop
nop
nop
mul x3,x1,x1
mul x3,x3,x3
mul x3,x3,x3
mul x3,x3,x3
mul x3,x3,x3
beq x2,x2,T
fmul f1,f2,f3
fmul f4,f2,f3
nop
T: sw x3,0(x20)
sw x3,4(x20)
lw x5,4(x20)
bne x2,x0,U
fmul f1,f2,f3
nop
nop
U: sw x3,8(x20)
lw x6,8(x20)
halt

# Structural conflicts: pairs of FP, memory, multiply and multiply+branch operations
.data
D: .float 1.0,2.0,3.0,4.0
.word 5,6,7,8
.text
la x20,D
flw f0,0(x20)
flw f1,4(x20)
flw f2,8(x20)
flw f3,12(x20)
fadd f4,f0,f1
fadd f5,f2,f3
fmul f6,f0,f2
fmul f7,f1,f3
lw x1,16(x20)
lw x2,20(x20)
sw x1,24(x20)
sw x2,28(x20)
mul x3,x1,x2
mul x4,x2,x2
mul x5,x1,x1
beq x1,x2,E
mul x6,x3,x4
E: mul x7,x3,x5
halt

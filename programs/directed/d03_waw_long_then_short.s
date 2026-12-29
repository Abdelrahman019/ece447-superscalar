# WAW: a slow write followed by a fast write to the same register
.data
D: .float 1.5,2.5,100.0
.text
la x20,D
flw f1,0(x20)
flw f2,4(x20)
li x1,7
fmul f3,f1,f2
flw f3,8(x20)
mul x2,x1,x1
addi x2,x0,5
fadd f4,f3,f1
add x3,x2,x2
mul x4,x1,x1
mul x4,x1,x3
lw x4,0(x20)
halt

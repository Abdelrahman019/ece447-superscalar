# Every unit busy together with crossing latencies and results used out of order
.data
D: .word 6,7
.float 0.5,8.0
.text
la x20,D
lw x1,0(x20)
lw x2,4(x20)
flw f1,8(x20)
flw f2,12(x20)
fmul f3,f1,f2
mul x3,x1,x2
lw x4,0(x20)
add x5,x1,x2
fadd f4,f3,f1
sub x6,x5,x4
mul x7,x3,x6
sw x7,0(x20)
fsw f4,4(x20)
lw x8,0(x20)
add x3,x8,x7
fadd f3,f4,f4
halt

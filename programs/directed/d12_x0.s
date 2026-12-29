# Writes to x0 are discarded and never bypassed
li x1,9
add x0,x1,x1
add x2,x0,x0
mul x0,x1,x1
add x3,x0,x1
jal x0,N
N: add x4,x0,x0
halt

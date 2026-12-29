# RAW on loads: use in the next slot, one cycle later and two cycles later
.data
D: .word 11,22,33,44
.text
la x20,D
lw x1,0(x20)
add x2,x1,x1
lw x3,4(x20)
nop
add x4,x3,x2
lw x5,8(x20)
nop
nop
nop
add x6,x5,x4
lw x7,12(x20)
sw x7,0(x20)
lw x8,0(x20)
halt

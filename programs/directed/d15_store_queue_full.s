# Twelve stores wait behind a slow chain, then are read back
.data
D: .space 64
.text
la x20,D
li x1,3
mul x1,x1,x1
mul x1,x1,x1
mul x1,x1,x1
mul x1,x1,x1
mul x1,x1,x1
mul x1,x1,x1
mul x1,x1,x1
mul x1,x1,x1
sw x1,0(x20)
sw x20,4(x20)
sw x20,8(x20)
sw x20,12(x20)
sw x20,16(x20)
sw x20,20(x20)
sw x20,24(x20)
sw x20,28(x20)
sw x20,32(x20)
sw x20,36(x20)
sw x20,40(x20)
sw x20,44(x20)
sw x20,48(x20)
lw x1,0(x20)
lw x2,4(x20)
lw x3,8(x20)
lw x4,12(x20)
lw x5,16(x20)
lw x6,20(x20)
lw x7,24(x20)
lw x8,28(x20)
lw x9,32(x20)
lw x10,36(x20)
lw x11,40(x20)
lw x12,44(x20)
lw x13,48(x20)
halt

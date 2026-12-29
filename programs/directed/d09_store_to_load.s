# Loads that hit older stores: youngest match wins, different addresses do not match
.data
D: .word 10,20,30,40
.text
la x20,D
li x1,111
li x2,222
sw x1,0(x20)
sw x2,0(x20)
lw x3,0(x20)
lw x4,4(x20)
sw x3,4(x20)
lw x5,4(x20)
sw x1,8(x20)
lw x6,0(x20)
lw x7,8(x20)
sw x4,8(x20)
lw x8,8(x20)
halt

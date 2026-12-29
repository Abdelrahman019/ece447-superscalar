# A load behind a store whose address depends on a slow multiply
.data
D: .word 1,2,3,4,5,6,7,8
.text
la x20,D
li x1,4
li x2,5
mul x3,x1,x2
add x4,x20,x3
sw x2,0(x4)
lw x5,20(x20)
lw x6,24(x20)
add x7,x5,x6
halt

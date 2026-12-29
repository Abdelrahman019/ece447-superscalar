# Extra benchmark: 6x6 integer matrix multiply
.data
A: .word 9,-13,4,16,-14,-1,19,16,10,5,-9,-16,-10,20,-11,18,12,-17,8,-6,-11,5,-8,0,17,2,1,-12,-15,-17,18,-3,0,-14,-10,0
B: .word 4,6,6,16,19,3,-1,20,4,-4,-9,-14,15,20,19,0,-14,9,16,17,-14,4,-19,-16,17,6,2,3,-4,6,15,-19,2,9,18,17
C: .space 144
.text
la x20,A
la x22,C
li x10,6
rows: la x21,B
li x11,6
cols: mv x1,x20
mv x2,x21
li x12,6
li x5,0
dot: lw x3,0(x1)
lw x4,0(x2)
mul x6,x3,x4
add x5,x5,x6
addi x1,x1,4
addi x2,x2,24
addi x12,x12,-1
bnez x12,dot
sw x5,0(x22)
addi x22,x22,4
addi x21,x21,4
addi x11,x11,-1
bnez x11,cols
addi x20,x20,24
addi x10,x10,-1
bnez x10,rows
halt

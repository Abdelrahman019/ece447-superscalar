# JAL and JALR: link values, call/return, jump into the second word of a pair
li x5,0
jal x1,F
addi x5,x5,1
jal x1,F
nop
jal x1,F
la x6,L
jalr x7,x6,0
li x5,-1
L: addi x5,x5,3
j Z
F: addi x5,x5,100
jr x1
Z: nop
halt

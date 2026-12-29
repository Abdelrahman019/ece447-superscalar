# More unresolved branches than checkpoints; the oldest one is mispredicted
li x1,1
mul x2,x1,x1
mul x2,x2,x2
mul x2,x2,x2
beq x2,x1,OUT
addi x3,x0,0
beq x2,x0,OUT
addi x4,x0,1
beq x2,x0,OUT
addi x5,x0,2
beq x2,x0,OUT
addi x6,x0,3
beq x2,x0,OUT
addi x7,x0,4
beq x2,x0,OUT
addi x8,x0,5
beq x2,x0,OUT
addi x9,x0,6
beq x2,x0,OUT
addi x10,x0,7
beq x2,x0,OUT
OUT: addi x12,x3,1
mul x5,x2,x1
beq x5,x0,Q
addi x13,x0,5
beq x5,x1,Q
addi x13,x0,6
Q: add x14,x13,x12
halt

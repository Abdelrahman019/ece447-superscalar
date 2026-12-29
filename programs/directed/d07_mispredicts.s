# Mispredictions both ways: taken forward branches and loop exits, nested
li x1,3
li x5,0
O: li x2,4
I: addi x5,x5,1
andi x3,x5,1
beqz x3,S
addi x6,x6,10
j T
S: addi x7,x7,1
T: addi x2,x2,-1
bnez x2,I
addi x1,x1,-1
bnez x1,O
blt x0,x5,F
li x8,99
F: bge x0,x5,G
li x9,42
G: nop
halt

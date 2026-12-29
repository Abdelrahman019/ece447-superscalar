# Extra (not from the sheet): 8 integer instructions that keep reusing x1 and x4, with multiplies
li x2,2
li x3,3
li x5,5
li x6,6
li x7,7
li x9,9
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
kernel:
mul x1,x2,x3
add x4,x1,x5
add x1,x6,x7
sub x8,x1,x5
mul x1,x9,x2
add x4,x1,x6
add x1,x5,x7
xor x10,x1,x3
kernel_end:
halt

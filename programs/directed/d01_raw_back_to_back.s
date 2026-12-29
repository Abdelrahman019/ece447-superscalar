# RAW chain: every instruction needs the previous result (EX->I bypass)
li x1,1
add x2,x1,x1
add x3,x2,x2
add x4,x3,x3
add x5,x4,x4
add x6,x5,x5
add x7,x6,x6
add x8,x7,x7
add x9,x8,x8
add x10,x9,x9
add x11,x10,x10
add x12,x11,x11
add x13,x12,x12
add x14,x13,x13
sub x15,x14,x1
xor x15,x15,x13
halt

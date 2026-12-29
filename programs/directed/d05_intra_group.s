# RAW, WAR and WAW between the two instructions of one issue group, both alignments
li x1,1
li x2,2
nop
nop
add x3,x1,x2
add x4,x3,x1
add x1,x2,x2
add x2,x1,x1
add x5,x1,x2
add x5,x2,x2
nop
add x6,x5,x1
add x5,x6,x6
add x7,x5,x6
add x7,x7,x7
halt

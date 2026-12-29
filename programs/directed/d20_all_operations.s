# Every ALU operation and every branch type, taken and not taken, plus an unsupported opcode
li x1,-7
li x2,3
li x3,0x12345678
add x4,x1,x2
sub x5,x1,x2
sll x6,x3,x2
slt x7,x1,x2
sltu x8,x1,x2
xor x9,x3,x1
srl x10,x1,x2
sra x11,x1,x2
or x12,x3,x1
and x13,x3,x1
slti x14,x1,-6
sltiu x15,x2,2
xori x16,x3,-1
ori x17,x3,0x0f
andi x18,x3,0x7f
slli x19,x3,5
srli x20,x1,28
srai x21,x1,1
lui x22,0xabcde
.insn 0x0000000b
beq x1,x2,L00
addi x23,x23,1
L00: addi x24,x24,1
beq x2,x1,L01
addi x23,x23,2
L01: addi x24,x24,1
beq x2,x2,L02
addi x23,x23,4
L02: addi x24,x24,1
bne x1,x2,L10
addi x23,x23,4
L10: addi x24,x24,1
bne x2,x1,L11
addi x23,x23,8
L11: addi x24,x24,1
bne x2,x2,L12
addi x23,x23,16
L12: addi x24,x24,1
blt x1,x2,L20
addi x23,x23,16
L20: addi x24,x24,1
blt x2,x1,L21
addi x23,x23,32
L21: addi x24,x24,1
blt x2,x2,L22
addi x23,x23,64
L22: addi x24,x24,1
bge x1,x2,L30
addi x23,x23,64
L30: addi x24,x24,1
bge x2,x1,L31
addi x23,x23,128
L31: addi x24,x24,1
bge x2,x2,L32
addi x23,x23,256
L32: addi x24,x24,1
bltu x1,x2,L40
addi x23,x23,256
L40: addi x24,x24,1
bltu x2,x1,L41
addi x23,x23,512
L41: addi x24,x24,1
bltu x2,x2,L42
addi x23,x23,1024
L42: addi x24,x24,1
bgeu x1,x2,L50
addi x23,x23,1024
L50: addi x24,x24,1
bgeu x2,x1,L51
addi x23,x23,7
L51: addi x24,x24,1
bgeu x2,x2,L52
addi x23,x23,7
L52: addi x24,x24,1
halt

# WAR: a waiting reader must get the old value although a younger write is ready first
.data
D: .float 3.0,4.0,9.0
.text
la x20,D
flw f1,0(x20)
flw f2,4(x20)
fmul f3,f1,f2
fadd f4,f3,f2
flw f2,8(x20)
li x1,3
li x2,4
mul x3,x1,x2
add x4,x3,x2
li x2,100
add x5,x2,x1
li x1,50
add x6,x1,x2
halt

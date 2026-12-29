# FP corner cases: cancellation, signed zero, overflow, infinity, NaN, flushed subnormals
.data
D: .word 0x3f800000,0xbf800000,0x7f7fffff,0x7f800000,0xff800000,0x00800000,0x3f000000,0x80000000,0x33800000
.text
la x20,D
flw f0,0(x20)
flw f1,4(x20)
flw f2,8(x20)
flw f3,12(x20)
flw f4,16(x20)
flw f5,20(x20)
flw f6,24(x20)
flw f7,28(x20)
flw f8,32(x20)
fadd f9,f0,f1
fadd f10,f2,f2
fadd f11,f3,f4
fmul f12,f5,f6
fmul f13,f3,f7
fadd f14,f7,f7
fadd f15,f0,f8
fmul f1,f1,f7
halt

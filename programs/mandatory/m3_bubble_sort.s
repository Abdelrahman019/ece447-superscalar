# Bubble sort of 24 integers; the inner loop is the compare-and-swap kernel.
.data
A: .word -80,196,37,-485,111,-115,-79,326,155,-371,-96,443,413,-114,-375,274,481,287,378,-203,-418,11,-38,64
.text
la x10,A
li x11,23            # comparisons in this pass
outer: mv x12,x10
mv x13,x11
inner: lw x5,0(x12)
lw x6,4(x12)
ble x5,x6,noswap
sw x6,0(x12)
sw x5,4(x12)
noswap: addi x12,x12,4
addi x13,x13,-1
bnez x13,inner
addi x11,x11,-1
bnez x11,outer
halt

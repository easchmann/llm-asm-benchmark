    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    movabs $0x0101010101010101, %r11
    xorl %ecx, %ecx
1:
    movq (%rsi,%rcx,8), %rax
    movq %rax, %rsi

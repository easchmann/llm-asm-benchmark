    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    testq   %rdi, %rdi
    jle     2f
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11
    xorl    %ecx, %ecx
1:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %rax
2:
    ret
    .size popcount, .-popcount

    .text
    .globl popcount
    .type popcount, @function

popcount:
    xorl %ecx, %ecx
.Lloop:
    movq (%rsi, %rcx, 8), %rax
    popcnt %rax, %rax
    movq %rax, (%rdx, %rcx, 8)
    incq %rcx
    cmpq %rcx, %rdi
    jne .Lloop
    ret

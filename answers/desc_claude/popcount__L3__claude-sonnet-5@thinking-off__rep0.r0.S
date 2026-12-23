    .text
    .globl popcount
    .type popcount, @function
popcount:
    /* rdi = n, rsi = a, rdx = counts */
    xorq    %rcx, %rcx          /* index = 0 */
.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movq    (%rsi,%rcx,8), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lloop
.Ldone:
    ret
    .size popcount, .-popcount

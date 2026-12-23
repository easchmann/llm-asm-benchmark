    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    /* End pointer: counts + n. */
    leaq    (%rdx,%rdi,8), %rdi

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    movq    (%rsi), %rax
    addq    $8, %rsi

    /* v -= (v >> 1) & 0x5555... */
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movq    %rax, %rcx
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax

    /* Each byte now receives the number of set bits in that byte. */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    /* Sum the eight byte counts; the result is in the top byte. */
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rdx
    cmpq    %rdi, %rdx
    jne     .Lloop

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

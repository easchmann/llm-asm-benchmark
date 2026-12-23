    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lpopcount_loop:
    movq (%rsi), %rax

    /* Two-bit counts: v -= (v >> 1) & 0x5555... */
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    /* Four-bit counts. */
    movq %rax, %rcx
    andq %r9, %rax
    shrq $2, %rcx
    andq %r9, %rcx
    addq %rcx, %rax

    /* Eight-bit counts. */
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    /* Sum the bytes; the total is in the high byte of the product. */
    imulq %r11, %rax
    shrq $56, %rax

    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lpopcount_loop

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

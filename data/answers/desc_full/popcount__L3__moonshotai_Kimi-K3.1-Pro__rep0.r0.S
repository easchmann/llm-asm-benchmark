    .text
    .globl popcount
    .type popcount, @function
popcount:
    testq   %rdi, %rdi
    jle     .Lpopcount_done

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lpopcount_loop:
    movq    (%rsi), %rax
    addq    $8, %rsi

    /* x = x - ((x >> 1) & 0x5555...) */
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    /* Combine adjacent two-bit counts. */
    movq    %rax, %rcx
    andq    %r9, %rcx
    shrq    $2, %rax
    andq    %r9, %rax
    addq    %rcx, %rax

    /* Produce an eight-bit population count in each byte. */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    /* Sum the eight byte counts into the most-significant byte. */
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rdx
    decq    %rdi
    jne     .Lpopcount_loop

.Lpopcount_done:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

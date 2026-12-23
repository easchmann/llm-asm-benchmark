    .text
    .globl popcount
    .type popcount, @function
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    movq    (%rsi), %rax

    # Count bits within each 2-bit field.
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # Combine adjacent 2-bit counts into 4-bit counts.
    movq    %rax, %rcx
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax

    # Combine adjacent 4-bit counts into per-byte counts.
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # Sum the eight byte counts in the most significant byte.
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

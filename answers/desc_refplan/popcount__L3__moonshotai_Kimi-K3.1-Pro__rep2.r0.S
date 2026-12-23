    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Lpopcount_loop:
    movq    (%rsi), %rax

    # v = v - ((v >> 1) & 0x5555555555555555)
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # The high byte of v * 0x0101010101010101 is the sum of its bytes.
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lpopcount_loop

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

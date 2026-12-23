    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4
popcount:
    # rdi = n, rsi = a, rdx = counts
    # Use 64-bit SWAR bit counting, requiring only baseline x86-64.
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    movq    (%rsi), %rax
    movq    %rax, %rcx

    # Sum adjacent bits: each 2-bit field becomes its bit count.
    shrq    $1, %rax
    andq    %r8, %rax
    subq    %rax, %rcx

    # Sum adjacent 2-bit fields into 4-bit fields.
    movq    %rcx, %rax
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax

    # Sum nibbles, leaving one population count per byte.
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # The multiply sums all eight byte counts into the top byte.
    imulq   %r11, %rax
    shrq    $56, %rax
    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

    ret
    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

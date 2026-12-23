    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    movabsq $0x0101010101010101, %rax
1:
    movq    (%rsi), %rcx
    movq    %rcx, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rcx
    movq    %rcx, %r8
    andq    %r10, %rcx
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %rcx
    movq    %rcx, %r8
    shrq    $4, %r8
    addq    %r8, %rcx
    andq    %r11, %rcx
    imulq   %rax, %rcx
    shrq    $56, %rcx
    movq    %rcx, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     1b
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits

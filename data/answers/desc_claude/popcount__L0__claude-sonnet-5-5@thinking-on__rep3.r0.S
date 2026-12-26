    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
1:
    movq    (%rsi), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $2, %rax
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax
    movq    %rax, %rcx
    shrq    $8, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $16, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $32, %rcx
    addq    %rcx, %rax
    andl    $0x7f, %eax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     1b
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits

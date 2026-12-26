    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabs $0x5555555555555555, %r9
    movabs $0x3333333333333333, %r10
    movabs $0x0f0f0f0f0f0f0f0f, %r11
    movabs $0x0101010101010101, %r8
1:
    movq (%rsi), %rax
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r9, %rcx
    subq %rcx, %rax
    movq %rax, %rcx
    andq %r10, %rcx
    shrq $2, %rax
    andq %r10, %rax
    addq %rcx, %rax
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r11, %rax
    imulq %r8, %rax
    shrq $56, %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz 1b
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits

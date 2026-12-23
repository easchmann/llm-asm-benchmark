    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    movq %rdi, %rcx
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    movq (%rsi), %rax

    movq %rax, %rdi
    shr $1, %rdi
    andq %r8, %rdi
    subq %rdi, %rax

    movq %rax, %rdi
    andq %r9, %rax
    shr $2, %rdi
    andq %r9, %rdi
    addq %rdi, %rax

    movq %rax, %rdi
    shr $4, %rdi
    addq %rdi, %rax
    andq %r10, %rax

    imulq %r11, %rax
    shr $56, %rax

    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jne .Lloop

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

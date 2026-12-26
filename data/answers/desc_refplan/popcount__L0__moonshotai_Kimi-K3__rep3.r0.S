    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    testq %rdi, %rdi
    jle .Ldone

    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    movq (%rsi), %rax

    /* v = v - ((v >> 1) & 0x5555...) */
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rax
    andq %r9, %rcx
    addq %rcx, %rax

    /* v = (v + (v >> 4)) & 0x0f0f... */
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    /* count = (v * 0x0101...) >> 56 */
    imulq %r11, %rax
    shrq $56, %rax

    movq %rax, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits

    .text
    .globl popcount
popcount:
    testq %rdi, %rdi
    jle .Ldone

    movq $0x5555555555555555, %r8
    movq $0x3333333333333333, %r9
    movq $0x0f0f0f0f0f0f0f0f, %r10
    movq $0x0101010101010101, %r11

.Lloop:
    movq (%rsi), %rax
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    movq %rax, %rcx
    andq %r9, %rax
    shrq $2, %rcx
    andq %r9, %rcx
    addq %rcx, %rax

    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    imulq %r11, %rax
    shrq $56, %rax

    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop

.Ldone:
    ret

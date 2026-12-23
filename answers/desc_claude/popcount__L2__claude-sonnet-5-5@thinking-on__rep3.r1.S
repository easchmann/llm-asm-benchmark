    .text
    .globl popcount
    .type popcount, @function
popcount:
    pushq %rbx
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    movabs $0x0101010101010101, %r11
    xorl %ecx, %ecx
1:
    movq (%rsi,%rcx,8), %rax
    movq %rax, %rbx
    shrq $1, %rbx
    andq %r8, %rbx
    subq %rbx, %rax
    movq %rax, %rbx
    shrq $2, %rbx
    andq %r9, %rax
    andq %r9, %rbx
    addq %rbx, %rax
    movq %rax, %rbx
    shrq $4, %rbx
    addq %rbx, %rax
    andq %r10, %rax
    imulq %r11, %rax
    shrq $56, %rax
    movq %rax, (%rdx,%rcx,8)
    incq %rcx
    cmpq %rdi, %rcx
    jl 1b
    popq %rbx
    ret
    .size popcount, .-popcount

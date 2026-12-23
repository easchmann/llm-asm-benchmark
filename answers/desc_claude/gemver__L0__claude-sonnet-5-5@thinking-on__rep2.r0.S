    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq 48(%rsp), %r10        # w
    movq 56(%rsp), %r11        # x
    movq 64(%rsp), %rax        # y
    movq 72(%rsp), %rbx        # z
    movq %rdi, %r15
    shlq $3, %r15              # row stride in bytes

    # loop 1
    xorq %r12, %r12
    movq %rsi, %r13
1:
    movsd (%rdx,%r12,8), %xmm2
    movsd (%r8,%r12,8), %xmm3
    xorq %r14, %r14
2:
    movsd (%rcx,%r14,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r13), %xmm5
    addsd %xmm4, %xmm5
    movsd (%r9,%r14,8), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r13)
    addq $8, %r13
    incq %r14
    cmpq %rdi, %r14
    jl 2b
    incq %r12
    cmpq %rdi, %r12
    jl 1b

    # loop 2
    xorq %r12, %r12
3:
    movsd (%r11,%r12,8), %xmm2
    leaq (%rsi,%r12,8), %r13
    xorq %r14, %r14
4:
    movsd %xmm1, %xmm4
    mulsd (%r13), %xmm4
    mulsd (%rax,%r14,8), %xmm4
    addsd %xmm4, %xmm2
    addq %r15, %r13
    incq %r14
    cmpq %rdi, %r14
    jl 4b
    movsd %xmm2, (%r11,%r12,8)
    incq %r12
    cmpq %rdi, %r12
    jl 3b

    # loop 3
    xorq %r12, %r12
5:
    movsd (%r11,%r12,8), %xmm2
    addsd (%rbx,%r12,8), %xmm2
    movsd %xmm2, (%r11,%r12,8)
    incq %r12
    cmpq %rdi, %r12
    jl 5b

    # loop 4
    xorq %r12, %r12
    movq %rsi, %r13
6:
    movsd (%r10,%r12,8), %xmm2
    xorq %r14, %r14
7:
    movsd %xmm0, %xmm4
    mulsd (%r13,%r14,8), %xmm4
    mulsd (%r11,%r14,8), %xmm4
    addsd %xmm4, %xmm2
    incq %r14
    cmpq %rdi, %r14
    jl 7b
    movsd %xmm2, (%r10,%r12,8)
    addq %r15, %r13
    incq %r12
    cmpq %rdi, %r12
    jl 6b

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

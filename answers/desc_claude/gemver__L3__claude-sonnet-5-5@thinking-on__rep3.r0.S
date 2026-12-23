    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    movq 40(%rsp), %r10        # w
    movq 48(%rsp), %r11        # x
    movq 56(%rsp), %rax        # y
    movq 64(%rsp), %rbx        # z

    # Loop 1: A += u1*v1^T + u2*v2^T
    movq %rsi, %r14
    xorl %r12d, %r12d
1:
    movsd (%rdx,%r12,8), %xmm2
    movsd (%r8,%r12,8), %xmm3
    xorl %r13d, %r13d
2:
    movsd (%rcx,%r13,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%r13,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    addsd (%r14,%r13,8), %xmm4
    movsd %xmm4, (%r14,%r13,8)
    incq %r13
    cmpq %rdi, %r13
    jb 2b
    leaq (%r14,%rdi,8), %r14
    incq %r12
    cmpq %rdi, %r12
    jb 1b

    # Loop 2: x += beta * A^T y
    movq %rsi, %r14
    xorl %r12d, %r12d
3:
    movsd (%rax,%r12,8), %xmm2
    mulsd %xmm1, %xmm2
    xorl %r13d, %r13d
4:
    movsd (%r14,%r13,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd (%r11,%r13,8), %xmm4
    movsd %xmm4, (%r11,%r13,8)
    incq %r13
    cmpq %rdi, %r13
    jb 4b
    leaq (%r14,%rdi,8), %r14
    incq %r12
    cmpq %rdi, %r12
    jb 3b

    # Loop 3: x += z
    xorl %r13d, %r13d
5:
    movsd (%r11,%r13,8), %xmm4
    addsd (%rbx,%r13,8), %xmm4
    movsd %xmm4, (%r11,%r13,8)
    incq %r13
    cmpq %rdi, %r13
    jb 5b

    # Loop 4: w += alpha * A x
    movq %rsi, %r14
    xorl %r12d, %r12d
6:
    xorpd %xmm2, %xmm2
    xorl %r13d, %r13d
7:
    movsd (%r14,%r13,8), %xmm4
    mulsd (%r11,%r13,8), %xmm4
    addsd %xmm4, %xmm2
    incq %r13
    cmpq %rdi, %r13
    jb 7b
    mulsd %xmm0, %xmm2
    addsd (%r10,%r12,8), %xmm2
    movsd %xmm2, (%r10,%r12,8)
    leaq (%r14,%rdi,8), %r14
    incq %r12
    cmpq %rdi, %r12
    jb 6b

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

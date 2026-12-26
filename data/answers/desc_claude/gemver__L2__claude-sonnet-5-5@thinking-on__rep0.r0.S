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
    movq 64(%rsp), %r14        # z

    # Step 1: A += u1 v1^T + u2 v2^T
    movq %rsi, %r13
    xorl %ebx, %ebx
1:
    movsd (%rdx,%rbx,8), %xmm2
    movsd (%r8,%rbx,8), %xmm3
    xorl %r12d, %r12d
2:
    movsd (%rcx,%r12,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%r12,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd (%r13,%r12,8), %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%r12,8)
    incq %r12
    cmpq %rdi, %r12
    jl 2b
    leaq (%r13,%rdi,8), %r13
    incq %rbx
    cmpq %rdi, %rbx
    jl 1b

    # Step 2: x += beta * A^T y
    movq %rsi, %r13
    xorl %ebx, %ebx
3:
    movsd (%rax,%rbx,8), %xmm2
    xorl %r12d, %r12d
4:
    movsd (%r13,%r12,8), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r11,%r12,8), %xmm3
    movsd %xmm3, (%r11,%r12,8)
    incq %r12
    cmpq %rdi, %r12
    jl 4b
    leaq (%r13,%rdi,8), %r13
    incq %rbx
    cmpq %rdi, %rbx
    jl 3b

    # x += z
    xorl %r12d, %r12d
5:
    movsd (%r11,%r12,8), %xmm3
    addsd (%r14,%r12,8), %xmm3
    movsd %xmm3, (%r11,%r12,8)
    incq %r12
    cmpq %rdi, %r12
    jl 5b

    # Step 3: w += alpha * A x
    movq %rsi, %r13
    xorl %ebx, %ebx
6:
    movsd (%r10,%rbx,8), %xmm2
    xorl %r12d, %r12d
7:
    movsd (%r13,%r12,8), %xmm3
    mulsd %xmm0, %xmm3
    mulsd (%r11,%r12,8), %xmm3
    addsd %xmm3, %xmm2
    incq %r12
    cmpq %rdi, %r12
    jl 7b
    movsd %xmm2, (%r10,%rbx,8)
    leaq (%r13,%rdi,8), %r13
    incq %rbx
    cmpq %rdi, %rbx
    jl 6b

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

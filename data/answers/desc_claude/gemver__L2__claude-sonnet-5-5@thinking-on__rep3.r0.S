    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    movq 32(%rsp), %r10        # w
    movq 40(%rsp), %r11        # x
    movq %rdi, %rax
    shlq $3, %rax              # row stride in bytes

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
    addsd (%r13,%r12,8), %xmm4
    movsd (%r9,%r12,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r13,%r12,8)
    incq %r12
    cmpq %rdi, %r12
    jb 2b
    addq %rax, %r13
    incq %rbx
    cmpq %rdi, %rbx
    jb 1b

    # Step 2: x += beta * A^T y ; x += z
    movq 48(%rsp), %rdx        # y
    movq 56(%rsp), %r8         # z
    movq %rsi, %r13
    xorl %ebx, %ebx
3:
    movsd (%rdx,%rbx,8), %xmm2
    xorl %r12d, %r12d
4:
    movsd (%r13,%r12,8), %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    addsd (%r11,%r12,8), %xmm4
    movsd %xmm4, (%r11,%r12,8)
    incq %r12
    cmpq %rdi, %r12
    jb 4b
    addq %rax, %r13
    incq %rbx
    cmpq %rdi, %rbx
    jb 3b

    xorl %r12d, %r12d
5:
    movsd (%r11,%r12,8), %xmm4
    addsd (%r8,%r12,8), %xmm4
    movsd %xmm4, (%r11,%r12,8)
    incq %r12
    cmpq %rdi, %r12
    jb 5b

    # Step 3: w += alpha * A x
    movq %rsi, %r13
    xorl %ebx, %ebx
6:
    movsd (%r10,%rbx,8), %xmm5
    xorl %r12d, %r12d
7:
    movsd (%r13,%r12,8), %xmm4
    mulsd %xmm0, %xmm4
    mulsd (%r11,%r12,8), %xmm4
    addsd %xmm4, %xmm5
    incq %r12
    cmpq %rdi, %r12
    jb 7b
    movsd %xmm5, (%r10,%rbx,8)
    addq %rax, %r13
    incq %rbx
    cmpq %rdi, %rbx
    jb 6b

    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

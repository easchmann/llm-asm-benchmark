    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    movq 32(%rsp), %r10        # w
    movq 40(%rsp), %r11        # x
    movq 48(%rsp), %rax        # y
    # z at 56(%rsp)

    # Step 1: A += u1*v1^T + u2*v2^T
    xorl %ebx, %ebx
    movq %rsi, %r12
.L1i:
    movsd (%rdx,%rbx,8), %xmm2
    movsd (%r8,%rbx,8), %xmm3
    xorl %r13d, %r13d
.L1j:
    movsd (%rcx,%r13,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%r13,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    addsd (%r12,%r13,8), %xmm4
    movsd %xmm4, (%r12,%r13,8)
    incq %r13
    cmpq %rdi, %r13
    jb .L1j
    leaq (%r12,%rdi,8), %r12
    incq %rbx
    cmpq %rdi, %rbx
    jb .L1i

    # Step 2: x += beta * A^T y
    xorl %ebx, %ebx
    movq %rsi, %r12
.L2i:
    movsd (%rax,%rbx,8), %xmm2
    mulsd %xmm1, %xmm2
    xorl %r13d, %r13d
.L2j:
    movsd (%r12,%r13,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r11,%r13,8), %xmm3
    movsd %xmm3, (%r11,%r13,8)
    incq %r13
    cmpq %rdi, %r13
    jb .L2j
    leaq (%r12,%rdi,8), %r12
    incq %rbx
    cmpq %rdi, %rbx
    jb .L2i

    # x += z
    movq 56(%rsp), %rax
    xorl %r13d, %r13d
.Lz:
    movsd (%r11,%r13,8), %xmm3
    addsd (%rax,%r13,8), %xmm3
    movsd %xmm3, (%r11,%r13,8)
    incq %r13
    cmpq %rdi, %r13
    jb .Lz

    # Step 3: w += alpha * A x
    xorl %ebx, %ebx
    movq %rsi, %r12
.L3i:
    pxor %xmm2, %xmm2
    xorl %r13d, %r13d
.L3j:
    movsd (%r12,%r13,8), %xmm3
    mulsd (%r11,%r13,8), %xmm3
    addsd %xmm3, %xmm2
    incq %r13
    cmpq %rdi, %r13
    jb .L3j
    mulsd %xmm0, %xmm2
    addsd (%r10,%rbx,8), %xmm2
    movsd %xmm2, (%r10,%rbx,8)
    leaq (%r12,%rdi,8), %r12
    incq %rbx
    cmpq %rdi, %rbx
    jb .L3i

    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

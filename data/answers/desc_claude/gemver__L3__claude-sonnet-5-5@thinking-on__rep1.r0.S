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
    movq 56(%rsp), %rbx        # y
    movq 64(%rsp), %r12        # z

    # Loop 1: A += u1*v1 + u2*v2
    movq %rsi, %r14
    xorl %eax, %eax
.L1i:
    movsd (%rdx,%rax,8), %xmm2
    movsd (%r8,%rax,8), %xmm3
    xorl %r13d, %r13d
.L1j:
    movsd (%rcx,%r13,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%r13,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd (%r14,%r13,8), %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r14,%r13,8)
    incq %r13
    cmpq %rdi, %r13
    jl .L1j
    leaq (%r14,%rdi,8), %r14
    incq %rax
    cmpq %rdi, %rax
    jl .L1i

    # Loop 2: x[j] += beta * A[i][j] * y[i]
    movq %rsi, %r14
    xorl %eax, %eax
.L2i:
    movsd (%rbx,%rax,8), %xmm2
    xorl %r13d, %r13d
.L2j:
    movsd (%r14,%r13,8), %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    addsd (%r11,%r13,8), %xmm4
    movsd %xmm4, (%r11,%r13,8)
    incq %r13
    cmpq %rdi, %r13
    jl .L2j
    leaq (%r14,%rdi,8), %r14
    incq %rax
    cmpq %rdi, %rax
    jl .L2i

    # x += z
    xorl %eax, %eax
.Lz:
    movsd (%r11,%rax,8), %xmm4
    addsd (%r12,%rax,8), %xmm4
    movsd %xmm4, (%r11,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .Lz

    # Loop 3: w[i] += alpha * A[i][j] * x[j]
    movq %rsi, %r14
    xorl %eax, %eax
.L3i:
    movsd (%r10,%rax,8), %xmm2
    xorl %r13d, %r13d
.L3j:
    movsd (%r14,%r13,8), %xmm4
    mulsd %xmm0, %xmm4
    mulsd (%r11,%r13,8), %xmm4
    addsd %xmm4, %xmm2
    incq %r13
    cmpq %rdi, %r13
    jl .L3j
    movsd %xmm2, (%r10,%rax,8)
    leaq (%r14,%rdi,8), %r14
    incq %rax
    cmpq %rdi, %rax
    jl .L3i

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

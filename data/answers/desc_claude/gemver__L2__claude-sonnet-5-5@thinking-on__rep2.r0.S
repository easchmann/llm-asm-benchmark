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
    movq 64(%rsp), %rbx        # y
    movq 72(%rsp), %r12        # z

    # Step 1: A += u1*v1^T + u2*v2^T
    movq %rsi, %r13
    xorq %rax, %rax
.L1i:
    movsd (%rdx,%rax,8), %xmm2
    movsd (%r8,%rax,8), %xmm3
    xorq %r14, %r14
.L1j:
    movsd (%rcx,%r14,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%r14,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd (%r13,%r14,8), %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%r14,8)
    incq %r14
    cmpq %rdi, %r14
    jl .L1j
    leaq (%r13,%rdi,8), %r13
    incq %rax
    cmpq %rdi, %rax
    jl .L1i

    # Step 2: x += beta * A^T y
    movq %rsi, %r13
    xorq %rax, %rax
.L2i:
    movsd (%rbx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    xorq %r14, %r14
.L2j:
    movsd (%r13,%r14,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd (%r11,%r14,8), %xmm4
    movsd %xmm4, (%r11,%r14,8)
    incq %r14
    cmpq %rdi, %r14
    jl .L2j
    leaq (%r13,%rdi,8), %r13
    incq %rax
    cmpq %rdi, %rax
    jl .L2i

    # x += z
    xorq %r14, %r14
.L2z:
    movsd (%r11,%r14,8), %xmm4
    addsd (%r12,%r14,8), %xmm4
    movsd %xmm4, (%r11,%r14,8)
    incq %r14
    cmpq %rdi, %r14
    jl .L2z

    # Step 3: w += alpha * A x
    movq %rsi, %r13
    xorq %rax, %rax
.L3i:
    xorpd %xmm2, %xmm2
    xorq %r14, %r14
.L3j:
    movsd (%r13,%r14,8), %xmm4
    mulsd (%r11,%r14,8), %xmm4
    addsd %xmm4, %xmm2
    incq %r14
    cmpq %rdi, %r14
    jl .L3j
    mulsd %xmm0, %xmm2
    addsd (%r10,%rax,8), %xmm2
    movsd %xmm2, (%r10,%rax,8)
    leaq (%r13,%rdi,8), %r13
    incq %rax
    cmpq %rdi, %rax
    jl .L3i

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

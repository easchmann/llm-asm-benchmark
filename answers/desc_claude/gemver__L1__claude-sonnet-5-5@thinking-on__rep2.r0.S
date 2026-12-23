    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    movq 40(%rsp), %rbx        # w
    movq 48(%rsp), %r12        # x
    movq 56(%rsp), %r13        # y
    movq %rdi, %r14
    shlq $3, %r14              # stride = n*8

    # Loop 1: update A
    xorl %eax, %eax
    movq %rsi, %r11
.L1i:
    vmovsd (%rdx,%rax,8), %xmm2
    vmovsd (%r8,%rax,8), %xmm3
    xorl %r10d, %r10d
.L1j:
    vmovsd (%rcx,%r10,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r11,%r10,8), %xmm4, %xmm4
    vmovsd (%r9,%r10,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%r10,8)
    incq %r10
    cmpq %rdi, %r10
    jne .L1j
    addq %r14, %r11
    incq %rax
    cmpq %rdi, %rax
    jne .L1i

    # Loop 2: x += beta * A^T y ; x += z
    movq 64(%rsp), %r8         # z
    xorl %eax, %eax
.L2i:
    vxorpd %xmm6, %xmm6, %xmm6
    leaq (%rsi,%rax,8), %r11
    xorl %r10d, %r10d
.L2j:
    vmovsd (%r11), %xmm4
    vmulsd (%r13,%r10,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm6, %xmm6
    addq %r14, %r11
    incq %r10
    cmpq %rdi, %r10
    jne .L2j
    vmulsd %xmm1, %xmm6, %xmm6
    vaddsd (%r12,%rax,8), %xmm6, %xmm6
    vaddsd (%r8,%rax,8), %xmm6, %xmm6
    vmovsd %xmm6, (%r12,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jne .L2i

    # Loop 3: w += alpha * A x
    xorl %eax, %eax
    movq %rsi, %r11
.L3i:
    vxorpd %xmm6, %xmm6, %xmm6
    xorl %r10d, %r10d
.L3j:
    vmovsd (%r11,%r10,8), %xmm4
    vmulsd (%r12,%r10,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm6, %xmm6
    incq %r10
    cmpq %rdi, %r10
    jne .L3j
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd (%rbx,%rax,8), %xmm6, %xmm6
    vmovsd %xmm6, (%rbx,%rax,8)
    addq %r14, %r11
    incq %rax
    cmpq %rdi, %rax
    jne .L3i

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver

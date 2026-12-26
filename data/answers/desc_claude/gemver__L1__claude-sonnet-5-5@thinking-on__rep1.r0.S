    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    movq 48(%rsp), %r10        # w
    movq 56(%rsp), %r11        # x
    movq 64(%rsp), %rbx        # y
    movq 72(%rsp), %rbp        # z
    movq %rdi, %r13
    shlq $3, %r13              # row stride in bytes

    # Phase 1: update A
    movq %rsi, %r12
    xorq %r14, %r14
.L1i:
    movsd (%rdx,%r14,8), %xmm2
    movsd (%r8,%r14,8), %xmm3
    xorl %eax, %eax
.L1j:
    movsd (%rcx,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%rax,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd (%r12,%rax,8), %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r12,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jb .L1j
    addq %r13, %r12
    incq %r14
    cmpq %rdi, %r14
    jb .L1i

    # Phase 2: x += beta * A^T y, then x += z
    xorq %r14, %r14
.L2i:
    xorpd %xmm4, %xmm4
    leaq (%rsi,%r14,8), %r12
    xorl %eax, %eax
.L2j:
    movsd (%r12), %xmm5
    mulsd (%rbx,%rax,8), %xmm5
    addsd %xmm5, %xmm4
    addq %r13, %r12
    incq %rax
    cmpq %rdi, %rax
    jb .L2j
    mulsd %xmm1, %xmm4
    addsd (%r11,%r14,8), %xmm4
    addsd (%rbp,%r14,8), %xmm4
    movsd %xmm4, (%r11,%r14,8)
    incq %r14
    cmpq %rdi, %r14
    jb .L2i

    # Phase 3: w += alpha * A x
    movq %rsi, %r12
    xorq %r14, %r14
.L3i:
    xorpd %xmm4, %xmm4
    xorl %eax, %eax
.L3j:
    movsd (%r12,%rax,8), %xmm5
    mulsd (%r11,%rax,8), %xmm5
    addsd %xmm5, %xmm4
    incq %rax
    cmpq %rdi, %rax
    jb .L3j
    mulsd %xmm0, %xmm4
    addsd (%r10,%r14,8), %xmm4
    movsd %xmm4, (%r10,%r14,8)
    addq %r13, %r12
    incq %r14
    cmpq %rdi, %r14
    jb .L3i

    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

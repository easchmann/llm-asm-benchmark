    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq 56(%rsp), %r10        # B
    movq 64(%rsp), %r11        # C
    movq 72(%rsp), %rbx        # D

    # Phase 1: tmp = alpha * A * B
    movq %r9, %r15             # A row pointer
    movq %rsi, %rbp
    shlq $3, %rbp              # stride of B rows = nj*8
    xorl %r12d, %r12d
.L1i:
    xorl %r13d, %r13d
.L1j:
    xorpd %xmm2, %xmm2
    leaq (%r10,%r13,8), %rax
    xorl %r14d, %r14d
.L1k:
    movsd (%r15,%r14,8), %xmm3
    mulsd (%rax), %xmm3
    addsd %xmm3, %xmm2
    addq %rbp, %rax
    incq %r14
    cmpq %rdx, %r14
    jne .L1k
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r8)
    addq $8, %r8
    incq %r13
    cmpq %rsi, %r13
    jne .L1j
    leaq (%r15,%rdx,8), %r15
    incq %r12
    cmpq %rdi, %r12
    jne .L1i

    # restore tmp base
    movq %rdi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    subq %rax, %r8

    # Phase 2: D = beta*D + tmp*C
    movq %r8, %r15             # tmp row pointer
    movq %rcx, %rbp
    shlq $3, %rbp              # stride of C rows = nl*8
    xorl %r12d, %r12d
.L2i:
    xorl %r13d, %r13d
.L2j:
    xorpd %xmm2, %xmm2
    leaq (%r11,%r13,8), %rax
    xorl %r14d, %r14d
.L2k:
    movsd (%r15,%r14,8), %xmm3
    mulsd (%rax), %xmm3
    addsd %xmm3, %xmm2
    addq %rbp, %rax
    incq %r14
    cmpq %rsi, %r14
    jne .L2k
    movsd (%rbx), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx)
    addq $8, %rbx
    incq %r13
    cmpq %rcx, %r13
    jne .L2j
    leaq (%r15,%rsi,8), %r15
    incq %r12
    cmpq %rdi, %r12
    jne .L2i

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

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
    movq 72(%rsp), %rax        # D

    # Phase 1: tmp = alpha * A * B
    xorq %r12, %r12
.L1i:
    movq %r12, %rbp
    imulq %rdx, %rbp
    leaq (%r9,%rbp,8), %r14    # A row i
    movq %r12, %r15
    imulq %rsi, %r15
    leaq (%r8,%r15,8), %r15    # tmp row i
    xorq %r13, %r13
.L1j:
    xorpd %xmm2, %xmm2
    leaq (%r10,%r13,8), %rbp   # B column j
    xorq %rbx, %rbx
.L1k:
    movsd (%r14,%rbx,8), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    leaq (%rbp,%rsi,8), %rbp
    incq %rbx
    cmpq %rdx, %rbx
    jb .L1k
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%r13,8)
    incq %r13
    cmpq %rsi, %r13
    jb .L1j
    incq %r12
    cmpq %rdi, %r12
    jb .L1i

    # Phase 2: D = beta*D + tmp * C
    xorq %r12, %r12
.L2i:
    movq %r12, %r14
    imulq %rsi, %r14
    leaq (%r8,%r14,8), %r14    # tmp row i
    movq %r12, %r15
    imulq %rcx, %r15
    leaq (%rax,%r15,8), %r15   # D row i
    xorq %r13, %r13
.L2j:
    xorpd %xmm2, %xmm2
    leaq (%r11,%r13,8), %rbp   # C column j
    xorq %rbx, %rbx
.L2k:
    movsd (%r14,%rbx,8), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    leaq (%rbp,%rcx,8), %rbp
    incq %rbx
    cmpq %rsi, %rbx
    jb .L2k
    movsd (%r15,%r13,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r15,%r13,8)
    incq %r13
    cmpq %rcx, %r13
    jb .L2j
    incq %r12
    cmpq %rdi, %r12
    jb .L2i

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

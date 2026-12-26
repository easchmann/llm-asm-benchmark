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
    movq %rsi, %r15
    shlq $3, %r15              # stride of B rows (bytes)
    xorl %ebx, %ebx            # i
.L1i:
    xorl %ebp, %ebp            # j
.L1j:
    xorpd %xmm2, %xmm2
    xorl %r12d, %r12d          # k
    movq %rbx, %r13
    imulq %rdx, %r13
    leaq (%r9,%r13,8), %r13    # &A[i*nk]
    leaq (%r10,%rbp,8), %r14   # &B[j]
.L1k:
    movsd (%r13), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %r13
    addq %r15, %r14
    incq %r12
    cmpq %rdx, %r12
    jb .L1k
    mulsd %xmm0, %xmm2
    movq %rbx, %r12
    imulq %rsi, %r12
    addq %rbp, %r12
    movsd %xmm2, (%r8,%r12,8)
    incq %rbp
    cmpq %rsi, %rbp
    jb .L1j
    incq %rbx
    cmpq %rdi, %rbx
    jb .L1i

    # Phase 2: D = beta*D + tmp*C
    movq %rcx, %r15
    shlq $3, %r15              # stride of C rows (bytes)
    xorl %ebx, %ebx
.L2i:
    xorl %ebp, %ebp
.L2j:
    movq %rbx, %r12
    imulq %rcx, %r12
    addq %rbp, %r12            # D index
    movsd (%rax,%r12,8), %xmm2
    mulsd %xmm1, %xmm2
    movq %rbx, %r13
    imulq %rsi, %r13
    leaq (%r8,%r13,8), %r13    # &tmp[i*nj]
    leaq (%r11,%rbp,8), %r14   # &C[j]
    movq %rsi, %rdx
.L2k:
    movsd (%r13), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %r13
    addq %r15, %r14
    decq %rdx
    jnz .L2k
    movsd %xmm2, (%rax,%r12,8)
    incq %rbp
    cmpq %rcx, %rbp
    jb .L2j
    incq %rbx
    cmpq %rdi, %rbx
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

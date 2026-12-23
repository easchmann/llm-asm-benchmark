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
    xorq %rax, %rax
.L1i:
    cmpq %rdi, %rax
    jge .L2start
    xorq %rbp, %rbp
.L1j:
    cmpq %rsi, %rbp
    jge .L1inext
    pxor %xmm2, %xmm2
    movq %rax, %r13
    imulq %rdx, %r13
    leaq (%r9,%r13,8), %r13    # &A[i*nk]
    leaq (%r10,%rbp,8), %r14   # &B[j]
    xorq %r12, %r12
.L1k:
    cmpq %rdx, %r12
    jge .L1kend
    movsd (%r13,%r12,8), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    leaq (%r14,%rsi,8), %r14
    incq %r12
    jmp .L1k
.L1kend:
    mulsd %xmm0, %xmm2
    movq %rax, %r15
    imulq %rsi, %r15
    addq %rbp, %r15
    movsd %xmm2, (%r8,%r15,8)
    incq %rbp
    jmp .L1j
.L1inext:
    incq %rax
    jmp .L1i

    # Phase 2: D = beta*D + tmp*C
.L2start:
    xorq %rax, %rax
.L2i:
    cmpq %rdi, %rax
    jge .Ldone
    xorq %rbp, %rbp
.L2j:
    cmpq %rcx, %rbp
    jge .L2inext
    movq %rax, %r15
    imulq %rcx, %r15
    addq %rbp, %r15
    movsd (%rbx,%r15,8), %xmm2
    mulsd %xmm1, %xmm2
    movq %rax, %r13
    imulq %rsi, %r13
    leaq (%r8,%r13,8), %r13    # &tmp[i*nj]
    leaq (%r11,%rbp,8), %r14   # &C[j]
    xorq %r12, %r12
.L2k:
    cmpq %rsi, %r12
    jge .L2kend
    movsd (%r13,%r12,8), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    leaq (%r14,%rcx,8), %r14
    incq %r12
    jmp .L2k
.L2kend:
    movsd %xmm2, (%rbx,%r15,8)
    incq %rbp
    jmp .L2j
.L2inext:
    incq %rax
    jmp .L2i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

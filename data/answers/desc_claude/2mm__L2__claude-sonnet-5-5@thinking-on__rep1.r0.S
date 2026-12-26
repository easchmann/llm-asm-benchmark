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
    xorq %r12, %r12            # i
.L1i:
    cmpq %rdi, %r12
    jae .L1done
    movq %r12, %rbp
    imulq %rdx, %rbp
    leaq (%r9,%rbp,8), %rbp    # A row pointer
    xorq %r13, %r13            # j
.L1j:
    cmpq %rsi, %r13
    jae .L1jdone
    pxor %xmm2, %xmm2
    leaq (%r10,%r13,8), %rbx   # &B[0][j]
    xorq %r14, %r14            # k
.L1k:
    movsd (%rbp,%r14,8), %xmm3
    mulsd (%rbx), %xmm3
    addsd %xmm3, %xmm2
    leaq (%rbx,%rsi,8), %rbx
    incq %r14
    cmpq %rdx, %r14
    jb .L1k
    mulsd %xmm0, %xmm2
    movq %r12, %r15
    imulq %rsi, %r15
    addq %r13, %r15
    movsd %xmm2, (%r8,%r15,8)
    incq %r13
    jmp .L1j
.L1jdone:
    incq %r12
    jmp .L1i
.L1done:

    # Phase 2: D = tmp * C + beta * D
    xorq %r12, %r12            # i
.L2i:
    cmpq %rdi, %r12
    jae .L2done
    movq %r12, %rbp
    imulq %rsi, %rbp
    leaq (%r8,%rbp,8), %rbp    # tmp row pointer
    xorq %r13, %r13            # l
.L2l:
    cmpq %rcx, %r13
    jae .L2ldone
    pxor %xmm2, %xmm2
    leaq (%r11,%r13,8), %rbx   # &C[0][l]
    xorq %r14, %r14            # j
.L2j:
    movsd (%rbp,%r14,8), %xmm3
    mulsd (%rbx), %xmm3
    addsd %xmm3, %xmm2
    leaq (%rbx,%rcx,8), %rbx
    incq %r14
    cmpq %rsi, %r14
    jb .L2j
    movq %r12, %r15
    imulq %rcx, %r15
    addq %r13, %r15
    movsd (%rax,%r15,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rax,%r15,8)
    incq %r13
    jmp .L2l
.L2ldone:
    incq %r12
    jmp .L2i
.L2done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

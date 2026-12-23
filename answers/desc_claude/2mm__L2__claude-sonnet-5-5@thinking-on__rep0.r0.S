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
    xorq %r12, %r12
.L1i:
    cmpq %rdi, %r12
    jge .L2start
    xorq %r13, %r13
.L1j:
    cmpq %rsi, %r13
    jge .L1inext
    pxor %xmm2, %xmm2
    movq %r12, %rax
    imulq %rdx, %rax
    leaq (%r9,%rax,8), %r15    # A row
    leaq (%r10,%r13,8), %rbp   # B column
    xorq %r14, %r14
.L1k:
    movsd (%r15,%r14,8), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    leaq (%rbp,%rsi,8), %rbp
    incq %r14
    cmpq %rdx, %r14
    jl .L1k
    mulsd %xmm0, %xmm2
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    movsd %xmm2, (%r8,%rax,8)
    incq %r13
    jmp .L1j
.L1inext:
    incq %r12
    jmp .L1i

    # Phase 2: D = tmp*C + beta*D
.L2start:
    xorq %r12, %r12
.L2i:
    cmpq %rdi, %r12
    jge .Ldone
    xorq %r13, %r13
.L2l:
    cmpq %rcx, %r13
    jge .L2inext
    pxor %xmm2, %xmm2
    movq %r12, %rax
    imulq %rsi, %rax
    leaq (%r8,%rax,8), %r15    # tmp row
    leaq (%r11,%r13,8), %rbp   # C column
    xorq %r14, %r14
.L2j:
    movsd (%r15,%r14,8), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    leaq (%rbp,%rcx,8), %rbp
    incq %r14
    cmpq %rsi, %r14
    jl .L2j
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movsd (%rbx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rbx,%rax,8)
    incq %r13
    jmp .L2l
.L2inext:
    incq %r12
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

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
    leaq (,%rsi,8), %rax       # byte stride of B rows
    movq %r9, %r15             # A row start
    xorq %r12, %r12
.L1i:
    cmpq %rdi, %r12
    jge .L1end
    xorq %r13, %r13
.L1j:
    cmpq %rsi, %r13
    jge .L1nexti
    xorpd %xmm2, %xmm2
    leaq (%r10,%r13,8), %rbp
    xorq %r14, %r14
.L1k:
    cmpq %rdx, %r14
    jge .L1kdone
    movsd (%r15,%r14,8), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    addq %rax, %rbp
    incq %r14
    jmp .L1k
.L1kdone:
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r8)
    addq $8, %r8
    incq %r13
    jmp .L1j
.L1nexti:
    leaq (%r15,%rdx,8), %r15
    incq %r12
    jmp .L1i
.L1end:
    # restore r8 to tmp base
    movq %rdi, %r12
    imulq %rsi, %r12
    shlq $3, %r12
    subq %r12, %r8

    # Phase 2: D = beta*D + tmp*C
    leaq (,%rcx,8), %rax       # byte stride of C rows
    xorq %r12, %r12
.L2i:
    cmpq %rdi, %r12
    jge .L2end
    xorq %r13, %r13
.L2j:
    cmpq %rcx, %r13
    jge .L2nexti
    xorpd %xmm2, %xmm2
    leaq (%r11,%r13,8), %rbp
    xorq %r14, %r14
.L2k:
    cmpq %rsi, %r14
    jge .L2kdone
    movsd (%r8,%r14,8), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    addq %rax, %rbp
    incq %r14
    jmp .L2k
.L2kdone:
    movsd (%rbx), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rbx)
    addq $8, %rbx
    incq %r13
    jmp .L2j
.L2nexti:
    leaq (%r8,%rsi,8), %r8
    incq %r12
    jmp .L2i
.L2end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

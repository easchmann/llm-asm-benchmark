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
    # after 6 pushes, stack args at 56(%rsp)=B, 64=C, 72=D
    movq 56(%rsp), %r10
    movq 64(%rsp), %r11
    movq 72(%rsp), %rax

    # Phase 1: tmp = alpha * A * B
    leaq 0(,%rsi,8), %rbp
    xorq %r12, %r12
.L1i:
    xorq %r13, %r13
.L1j:
    pxor %xmm2, %xmm2
    movq %r9, %r15
    leaq (%r10,%r13,8), %rbx
    xorq %r14, %r14
.L1k:
    movsd (%r15,%r14,8), %xmm3
    mulsd (%rbx), %xmm3
    addsd %xmm3, %xmm2
    addq %rbp, %rbx
    incq %r14
    cmpq %rdx, %r14
    jb .L1k
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r8)
    addq $8, %r8
    incq %r13
    cmpq %rsi, %r13
    jb .L1j
    leaq (%r9,%rdx,8), %r9
    incq %r12
    cmpq %rdi, %r12
    jb .L1i

    # reset tmp pointer
    movq %rdi, %r9
    imulq %rsi, %r9
    shlq $3, %r9
    subq %r9, %r8
    movq %r8, %r9

    # Phase 2: D = beta*D + tmp*C
    leaq 0(,%rcx,8), %rbp
    xorq %r12, %r12
.L2i:
    xorq %r13, %r13
.L2j:
    pxor %xmm2, %xmm2
    movq %r9, %r15
    leaq (%r11,%r13,8), %rbx
    xorq %r14, %r14
.L2k:
    movsd (%r15,%r14,8), %xmm3
    mulsd (%rbx), %xmm3
    addsd %xmm3, %xmm2
    addq %rbp, %rbx
    incq %r14
    cmpq %rsi, %r14
    jb .L2k
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax)
    addq $8, %rax
    incq %r13
    cmpq %rcx, %r13
    jb .L2j
    leaq (%r9,%rsi,8), %r9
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

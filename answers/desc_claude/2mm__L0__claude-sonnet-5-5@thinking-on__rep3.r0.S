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

    # ---- phase 1: tmp = alpha*A*B ----
    movq %rsi, %r15
    shlq $3, %r15              # nj*8
    xorl %ebx, %ebx
1:  # i loop
    xorl %ebp, %ebp
2:  # j loop
    xorpd %xmm2, %xmm2
    leaq (%r10,%rbp,8), %r14
    xorl %r12d, %r12d
3:  # k loop
    movsd (%r9,%r12,8), %xmm3
    mulsd %xmm0, %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    addq %r15, %r14
    incq %r12
    cmpq %rdx, %r12
    jb 3b
    movsd %xmm2, (%r8)
    addq $8, %r8
    incq %rbp
    cmpq %rsi, %rbp
    jb 2b
    leaq (%r9,%rdx,8), %r9
    incq %rbx
    cmpq %rdi, %rbx
    jb 1b

    # reset tmp pointer
    movq %rdi, %rbx
    imulq %rsi, %rbx
    shlq $3, %rbx
    subq %rbx, %r8

    # ---- phase 2: D = beta*D + tmp*C ----
    movq %rcx, %r15
    shlq $3, %r15              # nl*8
    xorl %ebx, %ebx
4:  # i loop
    xorl %ebp, %ebp
5:  # j loop
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    leaq (%r11,%rbp,8), %r14
    xorl %r12d, %r12d
6:  # k loop
    movsd (%r8,%r12,8), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    addq %r15, %r14
    incq %r12
    cmpq %rsi, %r12
    jb 6b
    movsd %xmm2, (%rax)
    addq $8, %rax
    incq %rbp
    cmpq %rcx, %rbp
    jb 5b
    leaq (%r8,%rsi,8), %r8
    incq %rbx
    cmpq %rdi, %rbx
    jb 4b

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

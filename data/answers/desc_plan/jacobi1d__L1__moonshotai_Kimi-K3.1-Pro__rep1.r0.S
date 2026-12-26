    .section .rodata
    .p2align 3
.Lthree:
    .double 3.0

    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Defensive checks; the contract guarantees n >= 3 and tsteps >= 1.
    cmpq $3, %rsi
    jl .Lreturn
    testq %rdi, %rdi
    jle .Lreturn

    # r8 = ((n - 2) & -4) + 1: first index not handled by vectors.
    # r9 = n - 1: one past the last interior index.
    leaq -2(%rsi), %r8
    andq $-4, %r8
    incq %r8
    leaq -1(%rsi), %r9

    vbroadcastsd .Lthree(%rip), %ymm3

.Ltime_step:
    # First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    movl $1, %eax
    cmpq %r8, %rax
    je .L_ab_tail_test

.L_ab_vector:
    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd  (%rdx,%rax,8), %ymm1
    vmovupd  8(%rdx,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq $4, %rax
    cmpq %r8, %rax
    jne .L_ab_vector

.L_ab_tail_test:
    cmpq %r9, %rax
    je .L_ba_begin

.L_ab_tail:
    vmovsd -8(%rdx,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vmovsd  8(%rdx,%rax,8), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rax,8)

    incq %rax
    cmpq %r9, %rax
    jne .L_ab_tail

.L_ba_begin:
    # Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    movl $1, %eax
    cmpq %r8, %rax
    je .L_ba_tail_test

.L_ba_vector:
    vmovupd -8(%rcx,%rax,8), %ymm0
    vmovupd  (%rcx,%rax,8), %ymm1
    vmovupd  8(%rcx,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)

    addq $4, %rax
    cmpq %r8, %rax
    jne .L_ba_vector

.L_ba_tail_test:
    cmpq %r9, %rax
    je .L_step_done

.L_ba_tail:
    vmovsd -8(%rcx,%rax,8), %xmm0
    vmovsd  (%rcx,%rax,8), %xmm1
    vmovsd  8(%rcx,%rax,8), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rax,8)

    incq %rax
    cmpq %r9, %rax
    jne .L_ba_tail

.L_step_done:
    decq %rdi
    jne .Ltime_step

    vzeroupper
    ret

.Lreturn:
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits

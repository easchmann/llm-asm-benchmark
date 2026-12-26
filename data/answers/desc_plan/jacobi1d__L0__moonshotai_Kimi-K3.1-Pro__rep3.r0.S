    .section .rodata
    .p2align 3
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Return without accessing memory for empty/invalid iteration ranges.
    cmpq    $2, %rsi
    jle     .Lreturn
    testq   %rdi, %rdi
    jle     .Lreturn

    # r9 = n - 1, the exclusive bound for interior elements.
    leaq    -1(%rsi), %r9

    # r10 = 1 + 4 * floor((n - 2) / 4), the vector-loop bound.
    leaq    -2(%rsi), %r10
    shrq    $2, %r10
    leaq    1(,%r10,4), %r10

    vbroadcastsd .Lthree(%rip), %ymm1
    xorl    %r8d, %r8d              # t = 0

.Ltime_loop:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0.
    movq    $1, %rax                # i = 1
    cmpq    %r10, %rax
    jge     .L_ab_scalar_test

.L_ab_vector:
    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .L_ab_vector

.L_ab_scalar_test:
    cmpq    %r9, %rax
    jge     .L_ba_setup

.L_ab_scalar:
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  8(%rdx,%rax,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    cmpq    %r9, %rax
    jl      .L_ab_scalar

.L_ba_setup:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0.
    movq    $1, %rax                # i = 1
    cmpq    %r10, %rax
    jge     .L_ba_scalar_test

.L_ba_vector:
    vmovupd -8(%rcx,%rax,8), %ymm0
    vmovupd (%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 8(%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .L_ba_vector

.L_ba_scalar_test:
    cmpq    %r9, %rax
    jge     .Lnext_step

.L_ba_scalar:
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vmovsd  (%rcx,%rax,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  8(%rcx,%rax,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)

    incq    %rax
    cmpq    %r9, %rax
    jl      .L_ba_scalar

.Lnext_step:
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Ltime_loop

.Lreturn:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits

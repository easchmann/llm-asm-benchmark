    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    # Defensive checks; the stated contract guarantees these do not trigger.
    testq   %rdi, %rdi
    jle     .Lreturn
    cmpq    $3, %rsi
    jl      .Lreturn

    # r8 = scalar exclusive bound (n - 1).
    # r9 = 1 + ((n - 2) & ~3), the vector exclusive bound.
    leaq    -1(%rsi), %r8
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r9

    vbroadcastsd .Lthree(%rip), %ymm2

.Ltime_loop:
    # First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0.
    movq    $1, %r10

.Lb_vector_loop:
    cmpq    %r9, %r10
    jge     .Lb_scalar_loop

    vmovupd -8(%rdx,%r10,8), %ymm0
    vmovupd  (%rdx,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r10,8)

    addq    $4, %r10
    jmp     .Lb_vector_loop

.Lb_scalar_loop:
    cmpq    %r8, %r10
    jge     .La_start

    vmovsd  -8(%rdx,%r10,8), %xmm0
    vmovsd   (%rdx,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rdx,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r10,8)

    incq    %r10
    jmp     .Lb_scalar_loop

    # Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0.
.La_start:
    movq    $1, %r10

.La_vector_loop:
    cmpq    %r9, %r10
    jge     .La_scalar_loop

    vmovupd -8(%rcx,%r10,8), %ymm0
    vmovupd  (%rcx,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rcx,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r10,8)

    addq    $4, %r10
    jmp     .La_vector_loop

.La_scalar_loop:
    cmpq    %r8, %r10
    jge     .Lnext_time_step

    vmovsd  -8(%rcx,%r10,8), %xmm0
    vmovsd   (%rcx,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rcx,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r10,8)

    incq    %r10
    jmp     .La_scalar_loop

.Lnext_time_step:
    decq    %rdi
    jne     .Ltime_loop

.Lreturn:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits

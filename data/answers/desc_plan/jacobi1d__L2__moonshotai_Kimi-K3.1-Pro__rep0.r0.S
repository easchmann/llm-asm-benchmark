    .section .rodata
    .align 8
.LCthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # r9 = n - 1, the exclusive interior endpoint.
    leaq    -1(%rsi), %r9

    # r10 = 1 + 4 * floor((n - 2) / 4).
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    leaq    1(%rax), %r10

    # All lanes contain 3.0; xmm2's low lane is used by the scalar tail.
    vbroadcastsd .LCthree(%rip), %ymm2

.Ltime_loop:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    movq    $1, %r8

.Lb_vector:
    cmpq    %r10, %r8
    jge     .Lb_scalar

    vmovupd -8(%rdx,%r8,8), %ymm0
    vmovupd (%rdx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)

    addq    $4, %r8
    jmp     .Lb_vector

.Lb_scalar:
    cmpq    %r9, %r8
    jge     .La_initialize

    vmovsd  -8(%rdx,%r8,8), %xmm0
    vmovsd  (%rdx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rdx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lb_scalar

.La_initialize:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    movq    $1, %r8

.La_vector:
    cmpq    %r10, %r8
    jge     .La_scalar

    vmovupd -8(%rcx,%r8,8), %ymm0
    vmovupd (%rcx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rcx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    jmp     .La_vector

.La_scalar:
    cmpq    %r9, %r8
    jge     .Lstep_done

    vmovsd  -8(%rcx,%r8,8), %xmm0
    vmovsd  (%rcx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rcx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)

    incq    %r8
    jmp     .La_scalar

.Lstep_done:
    decq    %rdi
    jne     .Ltime_loop

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits

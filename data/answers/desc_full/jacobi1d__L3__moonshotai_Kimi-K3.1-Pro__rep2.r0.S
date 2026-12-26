    .section .rodata
    .p2align 3
.Lthree:
    .double 3.0

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    # r9  = number of interior elements = n - 2
    # r10 = largest multiple of four not exceeding r9
    leaq    -2(%rsi), %r9
    movq    %r9, %r10
    andq    $-4, %r10

    vbroadcastsd .Lthree(%rip), %ymm3

.Ltime_loop:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    # r8 is k = i - 1, so output B[k+1].
    xorl    %r8d, %r8d

    .p2align 4
.Lb_vector:
    cmpq    %r10, %r8
    jae     .Lb_tail

    vmovupd (%rdx,%r8,8), %ymm0
    vaddpd  8(%rdx,%r8,8), %ymm0, %ymm0
    vaddpd  16(%rdx,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%r8,8)

    addq    $4, %r8
    jmp     .Lb_vector

.Lb_tail:
    cmpq    %r9, %r8
    jae     .La_begin

    vmovsd  (%rdx,%r8,8), %xmm0
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0
    vaddsd  16(%rdx,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%r8,8)

    incq    %r8
    jmp     .Lb_tail

.La_begin:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    xorl    %r8d, %r8d

    .p2align 4
.La_vector:
    cmpq    %r10, %r8
    jae     .La_tail

    vmovupd (%rcx,%r8,8), %ymm0
    vaddpd  8(%rcx,%r8,8), %ymm0, %ymm0
    vaddpd  16(%rcx,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%r8,8)

    addq    $4, %r8
    jmp     .La_vector

.La_tail:
    cmpq    %r9, %r8
    jae     .Lpass_done

    vmovsd  (%rcx,%r8,8), %xmm0
    vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0
    vaddsd  16(%rcx,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx,%r8,8)

    incq    %r8
    jmp     .La_tail

.Lpass_done:
    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits

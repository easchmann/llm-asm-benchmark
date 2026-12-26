    .section .rodata
    .align 8
.LC_three:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # r9  = 1 + ((n - 2) rounded down to a multiple of 4)
    # r11 = n - 1, the exclusive upper bound for interior indices
    leaq    -2(%rsi), %r9
    andq    $-4, %r9
    incq    %r9
    leaq    -1(%rsi), %r11

    # Keep 3.0 in all four vector lanes; xmm3 also serves scalar division.
    vbroadcastsd .LC_three(%rip), %ymm3

.Ltime_loop:
    # First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    movq    $1, %r10

.Lb_vector_loop:
    cmpq    %r9, %r10
    jge     .Lb_scalar_loop

    vmovupd -8(%rdx,%r10,8), %ymm0
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd 8(%rdx,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r10,8)

    addq    $4, %r10
    jmp     .Lb_vector_loop

.Lb_scalar_loop:
    cmpq    %r11, %r10
    jge     .La_begin

    vmovsd  -8(%rdx,%r10,8), %xmm0
    vmovsd  (%rdx,%r10,8), %xmm1
    vmovsd  8(%rdx,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r10,8)

    incq    %r10
    jmp     .Lb_scalar_loop

.La_begin:
    # Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    movq    $1, %r10

.La_vector_loop:
    cmpq    %r9, %r10
    jge     .La_scalar_loop

    vmovupd -8(%rcx,%r10,8), %ymm0
    vmovupd (%rcx,%r10,8), %ymm1
    vmovupd 8(%rcx,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r10,8)

    addq    $4, %r10
    jmp     .La_vector_loop

.La_scalar_loop:
    cmpq    %r11, %r10
    jge     .Lstep_done

    vmovsd  -8(%rcx,%r10,8), %xmm0
    vmovsd  (%rcx,%r10,8), %xmm1
    vmovsd  8(%rcx,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r10,8)

    incq    %r10
    jmp     .La_scalar_loop

.Lstep_done:
    decq    %rdi
    jne     .Ltime_loop

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits

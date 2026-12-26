    .text
    .globl jacobi1d
    .type  jacobi1d, @function
    .p2align 4

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # r11 = n - 1: interior indices satisfy i < n - 1.
    # r10 = n - 5: a four-element vector can start while i <= n - 5.
    leaq    -1(%rsi), %r11
    leaq    -5(%rsi), %r10
    vbroadcastsd .LC_three(%rip), %ymm2

.Ltime_step:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq    $1, %r8
    cmpq    %r10, %r8
    jg      .Lb_scalar_test

    .p2align 4
.Lb_vector:
    vmovupd -8(%rdx,%r8,8), %ymm0
    vmovupd  (%rdx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd  8(%rdx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)

    addq    $4, %r8
    cmpq    %r10, %r8
    jle     .Lb_vector

.Lb_scalar_test:
    cmpq    %r11, %r8
    jge     .La_initialize

.Lb_scalar:
    vmovsd  -8(%rdx,%r8,8), %xmm0
    vmovsd   (%rdx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd   8(%rdx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    cmpq    %r11, %r8
    jl      .Lb_scalar

.La_initialize:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq    $1, %r8
    cmpq    %r10, %r8
    jg      .La_scalar_test

    .p2align 4
.La_vector:
    vmovupd -8(%rcx,%r8,8), %ymm0
    vmovupd  (%rcx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd  8(%rcx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    cmpq    %r10, %r8
    jle     .La_vector

.La_scalar_test:
    cmpq    %r11, %r8
    jge     .Lstep_done

.La_scalar:
    vmovsd  -8(%rcx,%r8,8), %xmm0
    vmovsd   (%rcx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd   8(%rcx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)

    incq    %r8
    cmpq    %r11, %r8
    jl      .La_scalar

.Lstep_done:
    decq    %rdi
    jne     .Ltime_step

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC_three:
    .double 3.0

    .section .note.GNU-stack,"",@progbits

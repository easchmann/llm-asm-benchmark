    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # r10 holds the number of interior elements, n - 2.
    leaq    -2(%rsi), %r10
    vmovapd .Lthree(%rip), %ymm2

.Ltime_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movl    $1, %r8d                # i = 1
    movq    %r10, %r11              # elements remaining
    cmpq    $4, %r11
    jb      .Lb_tail

.Lb_vector:
    vmovupd -8(%rdx,%r8,8), %ymm0
    vaddpd  (%rdx,%r8,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)

    addq    $4, %r8
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lb_vector

.Lb_tail:
    testq   %r11, %r11
    jz      .Lb_done

.Lb_scalar:
    vmovsd  -8(%rdx,%r8,8), %xmm0
    vaddsd  (%rdx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    decq    %r11
    jnz     .Lb_scalar

.Lb_done:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movl    $1, %r8d                # i = 1
    movq    %r10, %r11              # elements remaining
    cmpq    $4, %r11
    jb      .La_tail

.La_vector:
    vmovupd -8(%rcx,%r8,8), %ymm0
    vaddpd  (%rcx,%r8,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .La_vector

.La_tail:
    testq   %r11, %r11
    jz      .La_done

.La_scalar:
    vmovsd  -8(%rcx,%r8,8), %xmm0
    vaddsd  (%rcx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)

    incq    %r8
    decq    %r11
    jnz     .La_scalar

.La_done:
    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .p2align 5
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0

    .section .note.GNU-stack,"",@progbits

    .section .rodata
    .align 8
.LCthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # r8 = number of interior elements (n - 2)
    movq    %rsi, %r8
    subq    $2, %r8
    vbroadcastsd .LCthree(%rip), %ymm3

.Ltime_loop:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    leaq    8(%rdx), %r10          # &A[1]
    leaq    8(%rcx), %r11          # &B[1]
    movq    %r8, %r9               # elements remaining

    cmpq    $4, %r9
    jb      .Lb_tail_test

    .p2align 4
.Lb_vector_loop:
    vmovupd -8(%r10), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd 8(%r10), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lb_vector_loop

.Lb_tail_test:
    testq   %r9, %r9
    jz      .La_setup

    .p2align 4
.Lb_scalar_loop:
    vmovsd  -8(%r10), %xmm0
    vaddsd  (%r10), %xmm0, %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    decq    %r9
    jnz     .Lb_scalar_loop

.La_setup:
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    leaq    8(%rcx), %r10          # &B[1]
    leaq    8(%rdx), %r11          # &A[1]
    movq    %r8, %r9

    cmpq    $4, %r9
    jb      .La_tail_test

    .p2align 4
.La_vector_loop:
    vmovupd -8(%r10), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd 8(%r10), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .La_vector_loop

.La_tail_test:
    testq   %r9, %r9
    jz      .Lnext_time_step

    .p2align 4
.La_scalar_loop:
    vmovsd  -8(%r10), %xmm0
    vaddsd  (%r10), %xmm0, %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    decq    %r9
    jnz     .La_scalar_loop

.Lnext_time_step:
    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits

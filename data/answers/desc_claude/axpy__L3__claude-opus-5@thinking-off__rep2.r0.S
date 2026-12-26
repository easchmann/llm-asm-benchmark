    .text
    .globl axpy
    .type   axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 *
 * y[i] += a * x[i]   for i in [0, n)
 */
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Broadcast a into ymm1 (all four lanes) */
    vbroadcastsd %xmm0, %ymm1

    xorq    %rax, %rax                  /* index i = 0 */

    /* ---- main loop: 16 elements per iteration ---- */
    movq    %rdi, %rcx
    andq    $-16, %rcx                  /* rcx = n & ~15 */
    jz      .Ltail8

.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  96(%rdx,%rax,8), %ymm5, %ymm5

    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    vmovupd %ymm4, 64(%rdx,%rax,8)
    vmovupd %ymm5, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Ltail8:
    /* ---- 8 elements at a time ---- */
    movq    %rdi, %rcx
    andq    $-8, %rcx
    cmpq    %rcx, %rax
    jae     .Ltail4

.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lloop8

.Ltail4:
    /* ---- 4 elements at a time ---- */
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Ltail2

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail2:
    /* ---- 2 elements at a time ---- */
    movq    %rdi, %rcx
    andq    $-2, %rcx
    cmpq    %rcx, %rax
    jae     .Ltail1

.Lloop2:
    vmovupd (%rsi,%rax,8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovupd %xmm2, (%rdx,%rax,8)
    addq    $2, %rax
    cmpq    %rcx, %rax
    jb      .Lloop2

.Ltail1:
    /* ---- final scalar element, if any ---- */
    cmpq    %rdi, %rax
    jae     .Lend

    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

.Lend:
    vzeroupper
.Ldone:
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits

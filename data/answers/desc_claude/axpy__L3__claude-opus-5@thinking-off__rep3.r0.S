    .text
    .globl axpy
    .type axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 */
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    /* broadcast a into ymm1 (low 128 also used for SSE path) */
    vbroadcastsd %xmm0, %ymm1

    xorq    %rax, %rax              /* index i */

    /* main loop: 16 doubles per iteration */
    movq    %rdi, %rcx
    andq    $-16, %rcx              /* rcx = n & ~15 */
    jz      .Ltail4_check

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

.Ltail4_check:
    /* process remaining in chunks of 4 */
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* rcx = n & ~3 */
    cmpq    %rcx, %rax
    jae     .Ltail1_check

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail1_check:
    cmpq    %rdi, %rax
    jae     .Lcleanup

.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lcleanup:
    vzeroupper
.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits

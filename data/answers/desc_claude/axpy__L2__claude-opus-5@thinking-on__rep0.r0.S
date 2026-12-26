/* call-id: 749448 */
/* void axpy(long n, double a, const double *x, double *y)
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *   y = a*x + y
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    testq   %rdi, %rdi
    jle     .Lend                       /* nothing to do for n <= 0 */

    vbroadcastsd %xmm0, %ymm1           /* ymm1 = { a, a, a, a }   (AVX2) */

    xorq    %rax, %rax                  /* i = 0 */

    /* ---- main loop: 16 elements (4 x ymm) per iteration ---- */
    movq    %rdi, %rcx
    andq    $-16, %rcx                  /* rcx = n rounded down to mult. of 16 */
    jz      .Ltail4

    .p2align 4
.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    vaddpd    (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  96(%rdx,%rax,8), %ymm5, %ymm5

    vmovupd %ymm2,   (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    vmovupd %ymm4, 64(%rdx,%rax,8)
    vmovupd %ymm5, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

    /* ---- 4 elements per iteration ---- */
.Ltail4:
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Ltail1

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

    /* ---- scalar remainder (0..3 elements) ---- */
.Ltail1:
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
.Lend:
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits

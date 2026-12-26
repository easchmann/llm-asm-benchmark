/* axpy: y[i] = a * x[i] + y[i], i = 0 .. n-1
 *
 * System V AMD64 calling convention:
 *   rdi  = n      (long)
 *   xmm0 = a      (double)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *)
 *
 * Uses AVX / AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    testq   %rdi, %rdi
    jle     .Lret                     /* nothing to do for n <= 0 */

    vbroadcastsd %xmm0, %ymm0         /* ymm0 = { a, a, a, a }  (AVX2) */

    xorq    %rcx, %rcx                /* i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %rdi, %r8
    andq    $-16, %r8                 /* r8 = n & ~15 */
    jz      .Lchk4

.Lloop16:
    vmulpd    0(%rsi,%rcx,8), %ymm0, %ymm1
    vmulpd   32(%rsi,%rcx,8), %ymm0, %ymm2
    vmulpd   64(%rsi,%rcx,8), %ymm0, %ymm3
    vmulpd   96(%rsi,%rcx,8), %ymm0, %ymm4

    vaddpd    0(%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd   32(%rdx,%rcx,8), %ymm2, %ymm2
    vaddpd   64(%rdx,%rcx,8), %ymm3, %ymm3
    vaddpd   96(%rdx,%rcx,8), %ymm4, %ymm4

    vmovupd  %ymm1,  0(%rdx,%rcx,8)
    vmovupd  %ymm2, 32(%rdx,%rcx,8)
    vmovupd  %ymm3, 64(%rdx,%rcx,8)
    vmovupd  %ymm4, 96(%rdx,%rcx,8)

    addq    $16, %rcx
    cmpq    %r8, %rcx
    jb      .Lloop16

    /* ---- 4 doubles per iteration ---- */
.Lchk4:
    movq    %rdi, %r9
    andq    $-4, %r9                  /* r9 = n & ~3 */
    cmpq    %r9, %rcx
    jae     .Lchk1

.Lloop4:
    vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r9, %rcx
    jb      .Lloop4

    /* ---- scalar remainder (0..3 elements) ---- */
.Lchk1:
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lloop1:
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop1

.Ldone:
    vzeroupper
.Lret:
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits

/* void axpy(long n, double a, const double *x, double *y);
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 *   y   -> %rdx
 *
 * Computes y[i] = a*x[i] + y[i] for 0 <= i < n.
 * Uses AVX (VEX-encoded) with 8-, 4-, and 1-element stages.
 * FMA is intentionally not used, so each element is rounded
 * the same way as the C expression a*x[i] + y[i].
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Lret                   /* n <= 0: nothing to do */

    vbroadcastsd %xmm0, %ymm0       /* ymm0 = {a, a, a, a} */

    xorl    %eax, %eax              /* i = 0 */

    /* ---- main loop: 8 doubles per iteration ---- */
    movq    %rdi, %r8
    andq    $-8, %r8                /* r8 = n rounded down to multiple of 8 */
    cmpq    %r8, %rax
    jae     .Lafter8

.Lloop8:
    vmovupd     (%rsi,%rax,8), %ymm1
    vmovupd   32(%rsi,%rax,8), %ymm2
    vmulpd      %ymm0, %ymm1, %ymm1
    vmulpd      %ymm0, %ymm2, %ymm2
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd    32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd     %ymm1, (%rdx,%rax,8)
    vmovupd     %ymm2, 32(%rdx,%rax,8)
    addq    $8, %rax
    cmpq    %r8, %rax
    jb      .Lloop8

.Lafter8:
    /* ---- one optional 4-element block ---- */
    movq    %rdi, %r8
    andq    $-4, %r8
    cmpq    %r8, %rax
    jae     .Ltail

    vmovupd     (%rsi,%rax,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rax,8)
    addq    $4, %rax

    /* ---- scalar tail: 0..3 remaining elements ---- */
.Ltail:
    cmpq    %rdi, %rax
    jae     .Lend

.Lscalar:
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vaddsd      (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar

.Lend:
    vzeroupper                      /* avoid AVX/SSE transition penalties */
.Lret:
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits

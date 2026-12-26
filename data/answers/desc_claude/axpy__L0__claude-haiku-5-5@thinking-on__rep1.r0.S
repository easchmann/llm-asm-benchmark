/* axpy.S - y[i] = a * x[i] + y[i] for i in [0, n)
 *
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * Uses AVX/AVX2 (VEX-encoded vmulpd/vaddpd, vbroadcastsd) for blocks of 4
 * doubles, then a scalar SSE2 tail. FMA is not used, so a*x[i] is rounded
 * before the addition, matching the C expression.
 */

    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4

axpy:
    test    %rdi, %rdi              /* if n <= 0, nothing to do */
    jle     .Lret

    vbroadcastsd %xmm0, %ymm1       /* ymm1 = {a, a, a, a} */

    mov     %rdi, %r8
    and     $-4, %r8                /* r8 = n rounded down to a multiple of 4 */
    xor     %ecx, %ecx              /* i = 0 */
    cmp     %r8, %rcx
    jae     .Ltail                  /* fewer than 4 elements: skip vector loop */

    .p2align 4
.Lvloop:
    vmovupd (%rsi,%rcx,8), %ymm2    /* ymm2 = x[i..i+3] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* ymm2 = a * x[i..i+3] */
    vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2  /* ymm2 += y[i..i+3] */
    vmovupd %ymm2, (%rdx,%rcx,8)    /* y[i..i+3] = ymm2 */
    add     $4, %rcx
    cmp     %r8, %rcx
    jb      .Lvloop

    vzeroupper                      /* avoid AVX/SSE transition penalties */

.Ltail:
    cmp     %rdi, %rcx
    jae     .Lret

    .p2align 4
.Lsloop:
    movsd   (%rsi,%rcx,8), %xmm2    /* xmm2 = x[i] */
    mulsd   %xmm0, %xmm2            /* xmm2 = a * x[i] */
    addsd   (%rdx,%rcx,8), %xmm2    /* xmm2 += y[i] */
    movsd   %xmm2, (%rdx,%rcx,8)    /* y[i] = xmm2 */
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lsloop

.Lret:
    ret

    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits

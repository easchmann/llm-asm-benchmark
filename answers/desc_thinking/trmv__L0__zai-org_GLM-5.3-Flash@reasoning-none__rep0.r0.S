/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes (L row-major, only lower triangle incl. diagonal is used):
 *
 *     for (i = 0; i < n; i++) {
 *         y[i] = 0.0;
 *         for (j = 0; j <= i; j++)
 *             y[i] += L[i*n + j] * x[j];
 *     }
 *
 * System V AMD64 ABI: rdi = n, rsi = L, rdx = x, rcx = y.
 * Leaf function, no stack frame, only caller-saved registers used.
 * Uses AVX (256-bit), no FMA, no AVX-512.
 */

    .text
    .p2align 4
    .globl  trmv
    .type   trmv, @function

trmv:
    movq    %rcx, %r8              /* r8  = running write pointer into y  */
    movq    %rsi, %r9              /* r9  = pointer to current row of L   */
    movq    %rdi, %rsi
    shlq    $3,  %rsi              /* rsi = row stride in bytes = 8*n     */
    movq    $1,  %r10              /* r10 = current row length (i+1)      */
                                   /* rdi = remaining row count           */

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0    /* vector accumulator A                */
    vxorpd  %ymm4, %ymm4, %ymm4    /* vector accumulator B                */
    vxorps  %xmm3, %xmm3, %xmm3    /* scalar accumulator (tail elements)  */

    movq    %rdx, %rcx             /* rcx = running read pointer into x   */
    movq    %r10, %rax             /* rax = len = i + 1                   */

    movq    %rax, %r11
    shrq    $3,  %r11              /* number of full 8-element groups     */
    testq   %r11, %r11
    jz      .Ltail4

    /* 8 elements per iteration: two independent 4-wide chains */
.Lpair:
    vmovupd (%r9),   %ymm1         /* L row chunk 1                       */
    vmovupd (%rcx),  %ymm2         /* x chunk 1                           */
    vmulpd  %ymm1,   %ymm2, %ymm2
    vaddpd  %ymm2,   %ymm0, %ymm0
    vmovupd 32(%r9),  %ymm1        /* L row chunk 2                       */
    vmovupd 32(%rcx), %ymm2        /* x chunk 2                           */
    vmulpd  %ymm1,   %ymm2, %ymm2
    vaddpd  %ymm2,   %ymm4, %ymm4
    addq    $64, %r9
    addq    $64, %rcx
    decq    %r11
    jnz     .Lpair

    /* one leftover 4-element chunk */
.Ltail4:
    testb   $4, %al
    jz      .Ltail_scalar
    vmovupd (%r9),  %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm1,  %ymm2, %ymm2
    vaddpd  %ymm2,  %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %rcx

    /* 1..3 leftover elements, scalar */
.Ltail_scalar:
    movq    %rax, %r11
    andq    $3,  %r11
    jz      .Lreduce
.Lscalar:
    vmovsd  (%r9),  %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1,  %xmm3, %xmm3
    addq    $8,  %r9
    addq    $8,  %rcx
    decq    %r11
    jnz     .Lscalar

    /* horizontal reduction and store */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vextractf128 $1, %ymm4, %xmm2
    vaddpd   %xmm1, %xmm0, %xmm0
    vaddpd   %xmm2, %xmm4, %xmm4
    vaddpd   %xmm4, %xmm0, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0   /* grand total in lane 0               */
    vaddsd   %xmm3, %xmm0, %xmm0   /* add scalar tail                     */
    vmovsd   %xmm0, (%r8)          /* store y[i]                          */

    addq    $8,   %r8              /* next y element                      */
    addq    %rsi, %r9              /* jump to next row of L               */
    addq    $1,   %r10             /* next row is one element longer      */
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size   trmv, .-trmv

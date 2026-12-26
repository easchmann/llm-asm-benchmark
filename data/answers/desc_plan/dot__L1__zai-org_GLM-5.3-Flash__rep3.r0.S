/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64: rdi = n (>= 1), rsi = x, rdx = y, return in xmm0.
 * Computes sum over i of x[i]*y[i] using AVX (256-bit) for the bulk
 * and scalar SSE tail for the remainder (n & 7).  No AVX-512, no calls.
 *
 * Register use:
 *   rsi, rdx : advancing pointers into x and y (64 B per main iteration)
 *   rax      : main-loop trip count (n >> 3)
 *   rdi      : tail count (n & 7)
 *   ymm0,ymm1: two vector accumulators (independent add dependency chains)
 *   ymm2..ymm5: per-iteration load/product temporaries
 *   xmm0     : scalar accumulator / final result
 */
    .text
    .globl dot
    .p2align 4
dot:
    /* Split n into block count and tail count. */
    mov     %rdi, %rax
    and     $7, %rdi            /* tail count, 0..7              */
    shr     $3, %rax            /* number of 8-element blocks    */

    /* Zero the vector accumulators. */
    vpxor   %xmm0, %xmm0, %xmm0
    vpxor   %xmm1, %xmm1, %xmm1

    /* Main loop: 8 doubles (2 x 4-lane vectors) per iteration. */
    test    %rax, %rax
    jz      .Ltail
.Lmain:
    vmovupd (%rsi), %ymm2        /* x[0..3]   */
    vmovupd (%rdx), %ymm3        /* y[0..3]   */
    vmulpd  %ymm3, %ymm2, %ymm2  /* products  */
    vaddpd  %ymm2, %ymm0, %ymm0  /* acc0 +=   */

    vmovupd 32(%rsi), %ymm4      /* x[4..7]   */
    vmovupd 32(%rdx), %ymm5      /* y[4..7]   */
    vmulpd  %ymm5, %ymm4, %ymm4  /* products  */
    vaddpd  %ymm4, %ymm1, %ymm1  /* acc1 +=   */

    add     $64, %rsi
    add     $64, %rdx
    dec     %rax
    jne     .Lmain

    /* Fold the two vector accumulators together. */
    vaddpd  %ymm1, %ymm0, %ymm0

.Ltail:
    /* Scalar tail: handle the remaining n & 7 elements. */
    test    %rdi, %rdi
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Ltail_loop

.Lreduce:
    /* Horizontal reduction of ymm0 -> xmm0 -> scalar double. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0  /* fold high 2 lanes into low 2 lanes */
    movhlps %xmm0, %xmm1         /* xmm1 = high lane of xmm0           */
    addsd   %xmm1, %xmm0         /* fold last lane                     */

    vzeroupper
    ret

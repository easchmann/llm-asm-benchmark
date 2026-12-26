    .text
    .globl  dot
    .type   dot, @function

/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n -> RDI, x -> RSI, y -> RDX, result -> XMM0.
 *
 * Register usage:
 *   RCX  : remaining element count
 *   RSI  : current pointer into x
 *   RDX  : current pointer into y
 *   YMM0 : accumulator, four running partial sums (one per lane)
 *   YMM1/YMM2 : temporaries for the vector loop
 *   XMM1 : scalar-loop temporary
 *   XMM3 : scalar tail accumulator (tail kept out of YMM0 until reduced)
 *
 * Main loop processes 4 doubles per iteration with 256-bit AVX
 * (vmovupd handles any alignment). The tail (n mod 4, 0..3 elements)
 * is done with scalar AVX double instructions. All floating point
 * instructions are VEX-encoded, so no SSE/AVX state mixing occurs.
 * vzeroupper clears the upper YMM state before returning.
 */
dot:
    movq    %rdi, %rcx              /* rcx = n */
    /* YMM0 = [0,0,0,0] */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Skip vector loop if fewer than 4 elements remain. */
    cmpq    $4, %rcx
    jb      .Lscalar

.Lvec_loop:
    vmovupd (%rsi), %ymm1          /* x[i..i+3] */
    vmovupd (%rdx), %ymm2          /* y[i..i+3] */
    vmulpd  %ymm2, %ymm1, %ymm1    /* x[i..i+3] * y[i..i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0    /* accumulate into the 4 lanes */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvec_loop             /* continue while 4+ elements remain */

.Lscalar:
    testq   %rcx, %rcx
    jz      .Lreduce_no_tail       /* n was a multiple of 4 */
    /* Tail sum in XMM3 so it can be folded into lane 0 before the
       horizontal reduction (keeps accumulation order sensible). */
    vxorpd  %xmm3, %xmm3, %xmm3
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1          /* x[i] */
    vmulsd  (%rdx), %xmm1, %xmm1   /* x[i] * y[i] */
    vaddsd  %xmm1, %xmm3, %xmm3    /* tail sum */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

    /* Fold tail sum into lane 0 of the accumulator. */
    vaddsd  %xmm3, %xmm0, %xmm0

.Lreduce_no_tail:
    /* Horizontal reduction of YMM0's four partial sums. */
    vextractf128 $1, %ymm0, %xmm1  /* XMM1 = [s2, s3] */
    vaddpd  %xmm1, %xmm0, %xmm0    /* XMM0 = [s0+s2, s1+s3] */
    vhaddpd %xmm0, %xmm0, %xmm0    /* low lane = (s0+s2) + (s1+s3) */

    vzeroupper
    ret

    .size   dot, .-dot

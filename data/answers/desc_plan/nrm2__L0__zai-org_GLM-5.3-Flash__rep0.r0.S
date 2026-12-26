/*
 * double nrm2(long n, const double *x)
 *
 * Computes sum of squares of x[0..n-1], then sqrt of it.
 * System V AMD64: n in RDI, x in RSI, result in XMM0.
 * AVX (VEX-encoded throughout), no AVX-512, no external calls.
 */
    .text
    .globl nrm2
    .type  nrm2, @function

nrm2:
    /* Zero accumulators (VEX zeroing also clears upper YMM halves) */
    vxorpd  %ymm0, %ymm0, %ymm0        /* vector accumulator #1 */
    vxorpd  %ymm1, %ymm1, %ymm1        /* vector accumulator #2 */
    vxorpd  %xmm2, %xmm2, %xmm2        /* scalar tail accumulator */

    /* RDI = remaining element count, RSI = current pointer */

    /*
     * Stage A: main loop, 8 doubles per iteration.
     * Continue while remaining >= 8 (unsigned 64-bit compare).
     */
.Lmain:
    cmp     $8, %rdi
    jb      .Lstep4

    vmovupd 0(%rsi),   %ymm3           /* elements i..i+3   */
    vmovupd 32(%rsi),  %ymm4           /* elements i+4..i+7 */
    vmulpd  %ymm3, %ymm3, %ymm3        /* square */
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm1, %ymm1

    add     $64, %rsi                  /* advance 8 doubles = 64 bytes */
    sub     $8, %rdi
    jmp     .Lmain

    /*
     * Stage B: 4-double cleanup loop.
     * Continue while remaining >= 4 (runs 0 or 1 times).
     */
.Lstep4:
    cmp     $4, %rdi
    jb      .Ltail

    vmovupd (%rsi), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    add     $32, %rsi                  /* advance 4 doubles = 32 bytes */
    sub     $4, %rdi
    jmp     .Lstep4

    /*
     * Stage C: scalar tail loop for the last 0..3 elements.
     */
.Ltail:
    test    %rdi, %rdi
    je      .Lreduce

    vmovsd  (%rsi), %xmm3              /* load x[i] */
    vmulsd  %xmm3, %xmm3, %xmm3        /* square it */
    vaddsd  %xmm3, %xmm2, %xmm2        /* add into tail accumulator */
    add     $8, %rsi                   /* advance 1 double */
    sub     $1, %rdi
    jmp     .Ltail

    /*
     * Reduction and return.
     */
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0        /* combine the two accumulators */

    vextractf128 $1, %ymm0, %xmm3      /* high lane -> xmm3 */
    vaddpd  %xmm3, %xmm0, %xmm0        /* xmm0 = (a0+a2, a1+a3) */

    vhaddpd %xmm0, %xmm0, %xmm0        /* each lane = full sum a0+a1+a2+a3 */
    vaddsd  %xmm2, %xmm0, %xmm0        /* add scalar tail sum (lane 0) */
    vsqrtsd %xmm0, %xmm0, %xmm0        /* final sqrt */

    vzeroupper
    ret

    .size nrm2, .-nrm2

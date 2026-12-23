/* double nrm2(long n, const double *x)
 *
 * System V AMD64, GNU assembler, AT&T syntax.
 * n    -> RDI (64-bit, n >= 1)
 * x    -> RSI
 * return value -> XMM0 (low double)
 *
 * Only base AVX (VEX 256-bit pd) and SSE2 are used; no FMA3, no AVX-512.
 * Leaf function: no callee-saved registers, no stack frame, no calls.
 */

    .text
    .globl  nrm2
    .p2align 4
nrm2:
    /* Register map:
     *   RSI : running pointer into x
     *   RCX : quad count q = n / 4 (Section A loop counter)
     *   R8  : remainder r = n mod 4 (selects Sections B and C)
     *   YMM0: AVX accumulator (4 double lanes)
     *   XMM2: SSE pair accumulator (2 double lanes), also absorbs tail
     *   XMM1/XMM3: scratch
     */

    movq    %rdi, %r8               /* copy of n                        */
    movq    %r8, %rcx
    shrq    $2, %rcx                /* q = n / 4                        */
    andq    $3, %r8                 /* r = n mod 4 (0..3)               */

    /* ---- Section A: AVX main loop, 4 doubles per iteration -------- */
    vxorpd  %ymm0, %ymm0, %ymm0    /* accumulator = 0                  */
    testq   %rcx, %rcx
    jz      .Lpairs                 /* no full quads (e.g. n < 4)       */
.Lquad:
    vmovupd (%rsi), %ymm1          /* load 4 doubles, unaligned        */
    vmulpd  %ymm1, %ymm1, %ymm1    /* square in place                  */
    vaddpd  %ymm1, %ymm0, %ymm0    /* accumulate                       */
    addq    $32, %rsi              /* advance 4 doubles = 32 bytes     */
    decq    %rcx
    jnz     .Lquad

    /* ---- Section B: SSE2 pair loop, 2 doubles per iteration ------- */
    /* After Section A at most 3 elements remain, so this runs 0 or 1
     * iteration; written as a conditional block. RSI still points at
     * the first unprocessed element.                                 */
.Lpairs:
    vxorpd  %xmm2, %xmm2, %xmm2    /* SSE accumulator = 0              */
    testb   $2, %r8b               /* is an element pair pending?      */
    jz      .Lscalar
    movupd  (%rsi), %xmm1          /* load 2 doubles, unaligned        */
    mulpd   %xmm1, %xmm1           /* square in place                  */
    addpd   %xmm1, %xmm2           /* accumulate into pair accum       */
    addq    $16, %rsi              /* advance 2 doubles = 16 bytes     */

    /* ---- Section C: scalar tail, 1 double ------------------------- */
    /* Present only when n is odd (r == 1 after pairs were consumed).  */
.Lscalar:
    testb   $1, %r8b
    jz      .Lreduce
    movsd   (%rsi), %xmm3          /* last double                      */
    mulsd   %xmm3, %xmm3           /* square it                        */
    addsd   %xmm3, %xmm2           /* fold into low lane of XMM2       */

    /* ---- Horizontal reduction and square root --------------------- */
    /* Fold YMM0 (4 lanes), XMM2 (2 lanes) into a single double.      */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1  /* high 2 lanes of AVX accum        */
    vaddpd  %xmm1, %xmm0, %xmm0    /* xmm0 = low half + high half      */
    addpd   %xmm2, %xmm0           /* fold in the SSE/tail accumulator */
    movhlps %xmm0, %xmm1           /* xmm1 = high double of xmm0       */
    addsd   %xmm1, %xmm0           /* horizontal lane add              */
    sqrtsd  %xmm0, %xmm0           /* result = sqrt(sum of squares)    */

    vzeroupper                     /* clean upper YMM halves for caller*/
    ret
    .size   nrm2, .-nrm2

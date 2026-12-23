/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64, GNU assembler, AT&T syntax.
 * n        -> rdi (64-bit element count, n >= 1)
 * x        -> rsi
 * y        -> rdx
 * returns  -> xmm0 (double)
 *
 * Unrolled 4-accumulator AVX main loop over blocks of 16 doubles,
 * a 4-wide vector tail loop, and a scalar loop for the final 0..3
 * elements.  Only volatile (caller-saved) registers are used, so no
 * callee-saved state is touched and no stack frame is needed.
 *
 * Horizontal reduction note (fixed): the pair order produced by the
 * VEX.256 HADDPD is easy to get wrong, and the whole YMM-level
 * vhaddpd scheme was the source of the previous wrong results.
 * Every 256-bit accumulator is now reduced with a scheme whose
 * semantics are unambiguous at every step:
 *
 *   vextractf128 $1, ymm, xmmT   ->  xmmT = [d2, d3]   (upper half)
 *   vaddpd  xmm_low, xmmT, xmmT  ->  xmmT = [d0+d2, d1+d3]
 *   vhaddpd  xmmT, xmmT, xmmT    ->  lane0 = (d1+d3)+(d0+d2) = total
 *
 * The last step relies only on the platform-independent, well-defined
 * legacy 128-bit HADDPD rule: DEST[63:0] = SRC1[127:64] + SRC1[63:0],
 * which with an identical source register is simply "sum of the two
 * doubles" in lane 0.  No YMM-level pairing is ever relied upon.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* ---- Phase 0: split n into q = n/16 and r = n mod 16 ---- */
    movq    %rdi, %rax              /* rax = q (main-loop trip count)        */
    movq    %rdi, %r8               /* r8  = r (remainder counter)           */
    andq    $15,  %r8               /* r = n & 15 (n >= 1, so exact)         */
    shrq    $4,   %rax              /* q = n >> 4 (logical, n positive)      */

    /* ---- Zero all vector accumulators (breaks dependency chains) ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4     /* tail vector accumulator */

    /* ---- Phase 1: main loop, 16 doubles per iteration ---- */
    testq   %rax, %rax
    jz      .Lmain_done

.Lmain_loop:
    vmovupd   0(%rsi), %ymm5
    vmovupd  32(%rsi), %ymm6
    vmovupd  64(%rsi), %ymm7
    vmovupd  96(%rsi), %ymm8

    vmulpd    0(%rdx), %ymm5, %ymm5
    vmulpd   32(%rdx), %ymm6, %ymm6
    vmulpd   64(%rdx), %ymm7, %ymm7
    vmulpd   96(%rdx), %ymm8, %ymm8

    vaddpd   %ymm5, %ymm0, %ymm0
    vaddpd   %ymm6, %ymm1, %ymm1
    vaddpd   %ymm7, %ymm2, %ymm2
    vaddpd   %ymm8, %ymm3, %ymm3

    addq    $128, %rsi              /* advance x by 16 doubles */
    addq    $128, %rdx              /* advance y by 16 doubles */
    decq    %rax
    jnz     .Lmain_loop

.Lmain_done:
    /* ---- Phase 2: combine the 4 lane accumulators ---- */
    vaddpd  %ymm2, %ymm0, %ymm0     /* ymm0 = lane0+lane2 sums */
    vaddpd  %ymm3, %ymm1, %ymm1     /* ymm1 = lane1+lane3 sums */
    vaddpd  %ymm1, %ymm0, %ymm0     /* ymm0 = [u0,u1,u2,u3] per-lane totals */

    /* ---- Final scalar accumulator ---- */
    vxorpd  %xmm7, %xmm7, %xmm7     /* running scalar total */

    /* ---- Reduce ymm0 to a scalar (unambiguous scheme) ---- */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = [u2, u3]            */
    vaddpd       %xmm0, %xmm1, %xmm1 /* xmm1 = [u0+u2, u1+u3]      */
    vhaddpd      %xmm1, %xmm1, %xmm1 /* xmm1 lane0 = u0+u1+u2+u3   */
    vaddsd       %xmm1, %xmm7, %xmm7 /* add main-loop total        */

    /* ---- Phase 3: 4-wide vector tail loop (while r8 >= 4) ---- */
    cmpq    $4, %r8
    jb      .Ltail_reduce

.Ltail4_loop:
    vmovupd (%rsi), %ymm5
    vmulpd  (%rdx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $32, %rsi               /* advance by 4 doubles */
    addq    $32, %rdx
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Ltail4_loop

.Ltail_reduce:
    /* Reduce ymm4 to a scalar with the same unambiguous scheme.
     * (Runs even when skipped: ymm4 is zero, contributing 0.)   */
    vextractf128 $1, %ymm4, %xmm6   /* xmm6 = [d2, d3]               */
    vaddpd       %xmm4, %xmm6, %xmm6 /* xmm6 = [d0+d2, d1+d3]         */
    vhaddpd      %xmm6, %xmm6, %xmm6 /* xmm6 lane0 = d0+d1+d2+d3      */
    vaddsd       %xmm6, %xmm7, %xmm7 /* add tail-vector total         */

.Lscalar:
    /* ---- Phase 4: scalar loop for the last 0..3 elements ---- */
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm5
    vmulsd  (%rdx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    vmovapd %xmm7, %xmm0            /* result in xmm0 (low lane) */
    vzeroupper
    ret

    .size   dot, .-dot

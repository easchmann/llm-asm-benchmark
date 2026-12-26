/* nrm2.S — double nrm2(long n, const double *x)
 *
 * AVX implementation.  Main loop squares and accumulates 8 doubles per
 * iteration using two independent 4-lane accumulators.  After the loop a
 * fully explicit, lane-aware horizontal reduction folds all accumulator
 * lanes into a scalar sum, a scalar loop handles the remaining n&7
 * elements, and VSQRTSD produces the result (no function calls).
 *
 * Fix vs. previous version: the old reduction
 *     vhaddpd %ymm1, %ymm1, %ymm1   (applied twice)
 * was wrong.  With identical 256-bit operands VHADDPD duplicates each
 * 128-bit lane's pair sum ({a0+a1, a0+a1, a2+a3, a2+a3}), so the two-step
 * vhaddpd sequence produced 2*(a0+a1) instead of a0+a1+a2+a3 — half the
 * accumulator lanes were silently dropped.  The reduction below avoids
 * vhaddpd entirely and pairs lanes explicitly with vextractf128 and
 * vunpckhpd, so every element is counted exactly once.
 */

    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    /* %xmm0 = scalar accumulator, eventually the result */
    vxorpd      %xmm0, %xmm0, %xmm0        /* acc = 0.0 */
    testq       %rdi, %rdi
    jle         .Lempty                    /* defensive: n <= 0 -> 0.0 */

    /* Split n into vector part (multiple of 8) and scalar tail. */
    movq        %rdi, %rax
    andq        $7, %rax                   /* tail count  = n & 7   */
    movq        %rdi, %rcx
    andq        $-8, %rcx                  /* vector count = n & ~7 */
    testq       %rcx, %rcx
    jz          .Ltail                     /* n < 8: skip vector loop */

    /* Main loop: 8 doubles per iteration, two 4-lane accumulators. */
    vxorpd      %ymm1, %ymm1, %ymm1
    vxorpd      %ymm2, %ymm2, %ymm2
.Lvector:
    vmovupd     (%rsi), %ymm3              /* x[i..i+3]  (alignment not assumed) */
    vmulpd      %ymm3, %ymm3, %ymm3        /* square */
    vaddpd      %ymm3, %ymm1, %ymm1        /* acc1 += */
    vmovupd     32(%rsi), %ymm4            /* x[i+4..i+7] */
    vmulpd      %ymm4, %ymm4, %ymm4        /* square */
    vaddpd      %ymm4, %ymm2, %ymm2        /* acc2 += */
    addq        $64, %rsi
    subq        $8, %rcx
    jnz         .Lvector

    /* Horizontal reduction, all cross-lane steps explicit.        */
    /* Here ymm1 = {a0,a1,a2,a3}, each a partial sum of squares.   */
    vaddpd      %ymm2, %ymm1, %ymm1        /* fold second accumulator */
    vextractf128 $0x1, %ymm1, %xmm2         /* xmm2 = {a2, a3}         */
    vaddpd      %xmm2, %xmm1, %xmm1         /* xmm1 = {a0+a2, a1+a3}   */
    vzeroupper                              /* ymm state no longer needed */
    vunpckhpd   %xmm1, %xmm1, %xmm2         /* xmm2 = {a1+a3, a1+a3}   */
    vaddsd      %xmm2, %xmm1, %xmm1         /* total = (a0+a2)+(a1+a3) */
    vaddsd      %xmm1, %xmm0, %xmm0         /* fold into scalar acc    */

    /* Scalar tail: remaining (n & 7) elements. */
.Ltail:
    testq       %rax, %rax
    jz          .Lfinish
.Ltail_loop:
    vmovsd      (%rsi), %xmm1
    vmulsd      %xmm1, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    addq        $8, %rsi
    decq        %rax
    jnz         .Ltail_loop

.Lfinish:
    vsqrtsd     %xmm0, %xmm0, %xmm0        /* result = sqrt(sum of squares) */
    ret

.Lempty:
    ret                                    /* %xmm0 already 0.0 */

    .size nrm2, .-nrm2

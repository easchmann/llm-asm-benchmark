/* nrm2 — Euclidean norm of a double vector.
 *
 *   double nrm2(long n, const double *x)   ==>  sqrt( x[0]^2 + ... + x[n-1]^2 )
 *
 * System V AMD64 ABI:  n in %rdi, x in %rsi, result returned in %xmm0.
 * Only SSE2 scalar double operations are used (no calls, no libc, no AVX-512).
 *
 * The summation is performed strictly in increasing index order, so the result
 * is bit-identical to a straightforward scalar loop
 *     double s = 0.0; for (i = 0; i < n; i++) s += x[i]*x[i]; return sqrt(s);
 * A small unroll (4) is used only to hide load/multiply latency; the four
 * additions of each block are still issued in index order, which keeps the
 * accumulation chain (and hence the rounding sequence) exactly unchanged.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        xorpd   %xmm0, %xmm0            /* s = 0.0 */

        movq    %rdi, %rcx
        andq    $3, %rcx                /* tail count = n % 4  (n >= 1) */
        jz      .Lblocks

.Ltail:                                 /* handle the first n%4 elements */
        movsd   (%rsi), %xmm1
        mulsd   %xmm1, %xmm1            /* x[i] * x[i] */
        addsd   %xmm1, %xmm0            /* s += ...     */
        addq    $8, %rsi
        decq    %rcx
        jnz     .Ltail

.Lblocks:
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* number of 4-element blocks = n/4 */
        jz      .Ldone

.Lblock:
        movsd   0(%rsi), %xmm1
        movsd   8(%rsi), %xmm2
        movsd   16(%rsi), %xmm3
        movsd   24(%rsi), %xmm4
        mulsd   %xmm1, %xmm1
        mulsd   %xmm2, %xmm2
        mulsd   %xmm3, %xmm3
        mulsd   %xmm4, %xmm4
        addsd   %xmm1, %xmm0            /* additions in index order */
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0
        addq    $32, %rsi
        decq    %rcx
        jnz     .Lblock

.Ldone:
        sqrtsd  %xmm0, %xmm0            /* return sqrt(s) */
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits

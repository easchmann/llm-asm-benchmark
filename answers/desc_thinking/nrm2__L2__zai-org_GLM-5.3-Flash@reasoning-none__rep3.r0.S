/* ---------------------------------------------------------------------------
 * nrm2.S -- Euclidean norm of a double vector.
 *
 *   double nrm2(long n, const double *x);
 *
 * Returns the Euclidean norm  ||x||_2 = sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 *
 * ABI  : System V AMD64  (n in %rdi, x in %rsi, result returned in %xmm0)
 * ISA  : SSE2 / AVX encodings only (no AVX-512, no external calls)
 * -------------------------------------------------------------------------*/

        .text
        .globl  nrm2
        .type   nrm2, @function
        .align  16
nrm2:
        /* %ymm0: accumulator, one partial sum of squares per 64-bit lane */
        vxorpd          %ymm0, %ymm0, %ymm0

        /* ---- peel one element when n is odd -------------------------------- */
        testq           $1, %rdi
        jz              .Lno_tail1
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm1, %xmm1, %xmm1     /* x*x                      */
        vaddsd          %xmm1, %xmm0, %xmm0     /* accumulate into lane 0   */
        addq            $8, %rsi
.Lno_tail1:

        /* ---- peel two elements when (n & 2) is set ------------------------- */
        testq           $2, %rdi
        jz              .Lno_tail2
        vmovupd         (%rsi), %xmm1
        vmulpd          %xmm1, %xmm1, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0     /* accumulate into lanes 0,1 */
        addq            $16, %rsi
.Lno_tail2:

        /* ---- main loop: 4 doubles per iteration ---------------------------- */
        /* %rdi still holds the original n; %rsi now points at the first     */
        /* full 4-element block, and floor(n/4) such blocks remain.          */
        shrq            $2, %rdi
        jz              .Lreduce
        .p2align        4
.Lloop4:
        vmovupd         (%rsi), %ymm1
        vmulpd          %ymm1, %ymm1, %ymm1
        vaddpd          %ymm1, %ymm0, %ymm0
        addq            $32, %rsi
        subq            $1, %rdi
        jnz             .Lloop4

.Lreduce:
        /* ---- horizontal reduction of the four partial sums ------------------ */
        vextractf128    $1, %ymm0, %xmm1        /* xmm1 = [s2, s3]          */
        vaddpd          %xmm1, %xmm0, %xmm0     /* [s0+s2, s1+s3]           */
        vhaddpd         %xmm0, %xmm0, %xmm0     /* lane 0 = grand total     */
        vsqrtsd         %xmm0, %xmm0, %xmm0     /* sqrt of the total        */

        vzeroupper
        ret

        .size   nrm2, .-nrm2

/* nrm2.S - Euclidean norm: returns sqrt(sum of x[i]*x[i]) for i in [0, n).
 *
 * double nrm2(long n, const double *x)
 *
 * System V AMD64 ABI:
 *   n -> %rdi (long)
 *   x -> %rsi (const double *)
 *   return value in %xmm0
 *
 * The accumulation is strictly sequential, matching the reference loop's
 * rounding order. Each product is a separate mulsd and addsd, so no FMA
 * contraction occurs. sqrt is computed with the sqrtsd instruction.
 */

    .text
    .globl nrm2
    .type  nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0            /* s = 0.0 */
    xorq    %rax, %rax              /* i = 0 */
    testq   %rdi, %rdi              /* if n <= 0, skip the loop */
    jle     .Lreduce

.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    /* xmm1 = x[i] */
    mulsd   %xmm1, %xmm1            /* xmm1 = x[i]*x[i] */
    addsd   %xmm1, %xmm0            /* s += x[i]*x[i] */
    incq    %rax                    /* i++ */
    cmpq    %rdi, %rax
    jl      .Lloop

.Lreduce:
    sqrtsd  %xmm0, %xmm0            /* s = sqrt(s) */
    ret

    .size  nrm2, .-nrm2

    .section .note.GNU-stack, "", @progbits

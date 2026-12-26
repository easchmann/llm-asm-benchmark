/* nrm2.S - Euclidean norm: returns sqrt(sum_i x[i]*x[i])
 *
 * double nrm2(long n, const double *x);
 *
 * System V AMD64 ABI:
 *   n -> %rdi
 *   x -> %rsi
 *   return value in %xmm0
 *
 * The summation order is sequential, matching the reference loop, so the
 * rounding behaviour is identical. Uses only SSE2 instructions.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4

nrm2:
    xorpd   %xmm0, %xmm0            /* s = 0.0                          */
    xorq    %rax, %rax              /* i = 0                            */
    testq   %rdi, %rdi              /* if n <= 0, skip the loop          */
    jle     .Lreduce

    .p2align 4
.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    /* t = x[i]                         */
    mulsd   %xmm1, %xmm1            /* t = x[i] * x[i]                  */
    addsd   %xmm1, %xmm0            /* s += t                           */
    incq    %rax                    /* i++                              */
    cmpq    %rdi, %rax              /* i < n ?                          */
    jl      .Lloop

.Lreduce:
    sqrtsd  %xmm0, %xmm0            /* s = sqrt(s)                      */
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits

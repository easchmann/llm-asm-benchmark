/* nrm2: Euclidean norm of a double vector, x86-64 SysV, GNU as (AT&T syntax).
 *
 * double nrm2(long n, const double *x)
 *   rdi = n  (n >= 1; n <= 0 yields 0.0)
 *   rsi = x
 *   returns sqrt(sum_{i=0}^{n-1} x[i]*x[i]) in xmm0
 *
 * The sum is accumulated strictly left to right, as in the reference
 * definition. No overflow/underflow scaling is performed.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0            /* s = 0.0                    */
    xorl    %eax, %eax              /* i = 0                      */
    testq   %rdi, %rdi
    jle     .Lfinish                /* n <= 0: sqrt(0.0) = 0.0    */

.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    /* xmm1 = x[i]                */
    mulsd   %xmm1, %xmm1            /* xmm1 = x[i]*x[i]           */
    addsd   %xmm1, %xmm0            /* s += x[i]*x[i]             */
    incq    %rax                    /* i++                        */
    cmpq    %rdi, %rax
    jl      .Lloop

.Lfinish:
    sqrtsd  %xmm0, %xmm0            /* xmm0 = sqrt(s)             */
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits

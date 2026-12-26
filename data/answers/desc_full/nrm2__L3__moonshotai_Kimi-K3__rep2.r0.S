/* nrm2.S -- Euclidean norm (2-norm) of a double-precision vector.
 *
 * double nrm2(long n, const double *x)
 *
 * System V calling convention:
 *   rdi = n, rsi = x, result returned in xmm0.
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    xorpd   %xmm0, %xmm0        /* accumulator 0 = 0.0 */
    xorpd   %xmm1, %xmm1        /* accumulator 1 = 0.0 */
    movq    %rsi, %rdx          /* walking pointer into x */
    movq    %rdi, %rcx
    shrq    $1, %rcx            /* number of element pairs */
    jz      .Ltail              /* fewer than 2 elements */

.Lloop:
    movsd   (%rdx), %xmm2       /* x[i] */
    mulsd   %xmm2, %xmm2        /* x[i]^2 */
    addsd   %xmm2, %xmm0
    movsd   8(%rdx), %xmm3      /* x[i+1] */
    mulsd   %xmm3, %xmm3        /* x[i+1]^2 */
    addsd   %xmm3, %xmm1
    addq    $16, %rdx           /* advance two doubles */
    decq    %rcx
    jnz     .Lloop

.Ltail:
    testb   $1, %dil            /* odd n? one element remains */
    jz      .Lcombine
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0

.Lcombine:
    addsd   %xmm1, %xmm0        /* total sum of squares */
    sqrtsd  %xmm0, %xmm0        /* Euclidean norm */
    ret
    .size   nrm2, .-nrm2

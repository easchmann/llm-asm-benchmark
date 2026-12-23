# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Cell j occupies 8 doubles = 56 bytes at q + 56*(j+1):
#   offset  0: rho,  8: u, 16: v, 24: w, 32: p, 40: gamma, 48: e
#
# Per iteration i, rsi points at cell i-1:
#   cell i-1 : rho @+0,  u @+8,  p @+32,  gamma @+40
#   cell i   : rho @+56, u @+64, p @+88,  gamma @+96
#   cell i+1 : rho @+112,u @+120,p @+144, gamma @+152

    .section .rodata
.LC_half:
    .double 0.5
.LC_tenth:
    .double 0.1
.LC_negone:
    .double -1.0
.LC_abs:
    .quad 0x7fffffffffffffff

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    /* keep tiny in xmm8, load constants */
    movsd    %xmm0, %xmm8
    movsd    .LC_half(%rip), %xmm9
    movsd    .LC_tenth(%rip), %xmm10
    movsd    .LC_negone(%rip), %xmm11
    movsd    .LC_abs(%rip), %xmm12
    mov      %rdi, %rcx                  /* loop counter = n */

.Lloop:
    /* c[i-1] -> xmm1 = sqrt(gamma*p / max(rho,tiny)) */
    movsd    40(%rsi), %xmm1             /* gamma[i-1] */
    movsd    32(%rsi), %xmm0             /* p[i-1] */
    mulsd    %xmm0, %xmm1
    movsd    0(%rsi), %xmm0              /* rho[i-1] */
    maxsd    %xmm8, %xmm0
    divsd    %xmm0, %xmm1
    sqrtsd   %xmm1, %xmm1

    /* c[i] -> xmm2 */
    movsd    96(%rsi), %xmm2             /* gamma[i] */
    mulsd    88(%rsi), %xmm2             /* * p[i] */
    movsd    56(%rsi), %xmm0             /* rho[i] */
    maxsd    %xmm8, %xmm0
    divsd    %xmm0, %xmm2
    sqrtsd   %xmm2, %xmm2

    /* c[i+1] -> xmm3 */
    movsd    152(%rsi), %xmm3            /* gamma[i+1] */
    mulsd    144(%rsi), %xmm3            /* * p[i+1] */
    movsd    112(%rsi), %xmm0            /* rho[i+1] */
    maxsd    %xmm8, %xmm0
    divsd    %xmm0, %xmm3
    sqrtsd   %xmm3, %xmm3

    /* xmm4 = 0.5 * pmin = 0.5 * min(p[i-1], p[i], p[i+1]) */
    movsd    32(%rsi), %xmm4
    minsd    88(%rsi), %xmm4
    minsd    144(%rsi), %xmm4
    mulsd    %xmm9, %xmm4

    /* xmm1 = -(0.1 * cmin) = -(0.1 * min(c[i-1], c[i], c[i+1])) */
    minsd    %xmm2, %xmm1
    minsd    %xmm3, %xmm1
    mulsd    %xmm10, %xmm1
    mulsd    %xmm11, %xmm1

    /* xmm5 = div = 0.5 * (u[i+1] - u[i-1]) */
    movsd    120(%rsi), %xmm5
    subsd    8(%rsi), %xmm5
    mulsd    %xmm9, %xmm5

    /* xmm6 = grad = |0.5 * (p[i+1] - p[i-1])| */
    movsd    144(%rsi), %xmm6
    subsd    32(%rsi), %xmm6
    mulsd    %xmm9, %xmm6
    andpd    %xmm12, %xmm6

    /* condition 1: grad >= 0.5 * pmin */
    comisd   %xmm4, %xmm6                /* compare grad vs rhs */
    setae    %al

    /* condition 2: -(0.1 * cmin) >= div  <=>  div <= -(0.1 * cmin) */
    comisd   %xmm1, %xmm5                /* compare div vs -0.1*cmin */
    setbe    %r8b
    and      %r8b, %al
    movzbq   %al, %rax
    mov      %rax, (%rdx)                /* shock[i] = 0 or 1 */

    add      $56, %rsi                   /* advance to cell i */
    add      $8, %rdx                    /* advance shock pointer */
    dec      %rcx
    jnz      .Lloop
    ret
.Lend_spark_shockdetect:
    .size spark_shockdetect, .Lend_spark_shockdetect - spark_shockdetect

/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell i (-1 <= i <= n) occupies q + 56*(i+1) bytes:
 *   0: density, 8: u, 16: v, 24: w, 32: pressure, 40: gamma, 48: energy
 *
 * Loop over i = 0..n-1 with r8 pointing at cell i-1, r10 at cell i,
 * r11 at cell i+1. Only SSE2 scalar instructions are used.
 * Only caller-saved registers are touched, so no stack frame is needed.
 */

    .section .rodata
    .p2align 4
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lneg01:
    .double -0.1

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

/* SOUND base, dst
 * dst = sqrt(gamma * p / max(rho, tiny))
 * Uses xmm1 as scratch, reads tiny from xmm0.
 */
    .macro SOUND base, dst
    movsd   0(\base), %xmm1        /* rho */
    maxsd   %xmm0, %xmm1           /* den = (rho > tiny) ? rho : tiny */
    movsd   40(\base), \dst        /* gamma */
    mulsd   32(\base), \dst        /* gamma * p */
    divsd   %xmm1, \dst            /* gamma * p / den */
    sqrtsd  \dst, \dst             /* sound speed */
    .endm

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx             /* loop counter = n */
    movq    %rsi, %r8              /* r8 -> cell i-1 (for i = 0 this is cell -1) */
    movq    %rdx, %r9              /* r9 -> shock[i] */

.Lloop:
    leaq    56(%r8), %r10          /* cell i   */
    leaq    112(%r8), %r11         /* cell i+1 */

    SOUND   %r8,  %xmm4            /* c(i-1) */
    SOUND   %r10, %xmm5            /* c(i)   */
    SOUND   %r11, %xmm6            /* c(i+1) */

    /* xmm4 = cmin = min of the three sound speeds */
    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4

    /* xmm7 = 0.5 * pmin */
    movsd   32(%r8), %xmm7
    minsd   32(%r10), %xmm7
    minsd   32(%r11), %xmm7
    mulsd   .Lhalf(%rip), %xmm7

    /* xmm8 = 0.5 * |p(i+1) - p(i-1)| */
    movsd   32(%r11), %xmm8
    subsd   32(%r8), %xmm8
    andpd   .Labsmask(%rip), %xmm8
    mulsd   .Lhalf(%rip), %xmm8

    /* condition 1: 0.5*|dp| >= 0.5*pmin  (ordered; NaN fails) */
    comisd  %xmm7, %xmm8           /* compare xmm8 with xmm7 */
    jb      .Lzero

    /* xmm9 = 0.5 * (u(i+1) - u(i-1)) */
    movsd   8(%r11), %xmm9
    subsd   8(%r8), %xmm9
    mulsd   .Lhalf(%rip), %xmm9

    /* xmm10 = -0.1 * cmin */
    movapd  %xmm4, %xmm10
    mulsd   .Lneg01(%rip), %xmm10

    /* condition 2: 0.5*du <= -0.1*cmin  (i.e. rhs >= lhs) */
    comisd  %xmm9, %xmm10          /* compare xmm10 with xmm9 */
    jb      .Lzero

    movq    $1, (%r9)
    jmp     .Lnext

.Lzero:
    movq    $0, (%r9)

.Lnext:
    addq    $56, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits

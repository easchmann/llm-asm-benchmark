/* spark_shockdetect: x86-64, System V, GNU as (AT&T)
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * cell j lives at q + 56*(j+1) bytes; cell i-1 therefore at q + 56*i.
 * field byte offsets within a cell:
 *   density 0, x-velocity 8, pressure 32, gamma 40
 */

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.Lhalf:
    .double 0.5
.Lnegtenth:
    .double -0.1

    .text
spark_shockdetect:
    movsd   %xmm0, %xmm8            /* xmm8 = tiny */
    xorl    %ecx, %ecx              /* i = 0 */
    movq    %rsi, %r8               /* r8 = &cell(i-1) = q + 56*i */

.Lloop:
    /* ---- condition 1:
       0.5*|p(i+1)-p(i-1)| >= 0.5*min(p(i-1),p(i),p(i+1)) */
    movsd   32(%r8), %xmm1          /* p(i-1) */
    movsd   88(%r8), %xmm2          /* p(i)   */
    movsd   144(%r8), %xmm3         /* p(i+1) */
    movsd   %xmm1, %xmm4
    minsd   %xmm2, %xmm4
    minsd   %xmm3, %xmm4            /* min pressure */
    mulsd   .Lhalf(%rip), %xmm4     /* 0.5 * minp */
    subsd   %xmm1, %xmm3            /* p(i+1)-p(i-1) */
    andpd   .Labsmask(%rip), %xmm3  /* |dp| */
    mulsd   .Lhalf(%rip), %xmm3     /* 0.5*|dp| */
    xorl    %r9d, %r9d
    comisd  %xmm4, %xmm3            /* 0.5*|dp| >= 0.5*minp ? */
    setae   %r9b

    /* ---- sound speeds c = sqrt(gamma*p/max(rho,tiny)) for the 3 cells */
    movsd   40(%r8), %xmm1          /* gamma(i-1) */
    mulsd   32(%r8), %xmm1          /* gamma*p */
    movsd   0(%r8), %xmm2           /* rho(i-1) */
    maxsd   %xmm8, %xmm2            /* max(rho, tiny) */
    divsd   %xmm2, %xmm1
    sqrtsd  %xmm1, %xmm1            /* c(i-1) */

    movsd   96(%r8), %xmm2          /* gamma(i) */
    mulsd   88(%r8), %xmm2          /* *p(i) */
    movsd   56(%r8), %xmm3          /* rho(i) */
    maxsd   %xmm8, %xmm3
    divsd   %xmm3, %xmm2
    sqrtsd  %xmm2, %xmm2            /* c(i) */

    movsd   152(%r8), %xmm3         /* gamma(i+1) */
    mulsd   144(%r8), %xmm3         /* *p(i+1) */
    movsd   112(%r8), %xmm4         /* rho(i+1) */
    maxsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3            /* c(i+1) */

    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1            /* min sound speed */
    mulsd   .Lnegtenth(%rip), %xmm1 /* -0.1 * minC */

    /* ---- condition 2:
       0.5*(u(i+1)-u(i-1)) <= -0.1*minC */
    movsd   120(%r8), %xmm2         /* u(i+1) */
    subsd   8(%r8), %xmm2           /* u(i+1)-u(i-1) */
    mulsd   .Lhalf(%rip), %xmm2     /* 0.5*du */
    xorl    %r10d, %r10d
    comisd  %xmm2, %xmm1            /* -0.1*minC >= 0.5*du ? */
    setae   %r10b

    /* ---- combine and store (0 or 1 as a 64-bit long) */
    andl    %r10d, %r9d
    movq    %r9, (%rdx,%rcx,8)

    addq    $56, %r8                /* advance to next cell i-1 */
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits

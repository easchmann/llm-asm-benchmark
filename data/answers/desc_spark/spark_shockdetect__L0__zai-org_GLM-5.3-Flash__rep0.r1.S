    .text
    .p2align 4
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
   SysV args: n = %rdi, q = %rsi, tiny = %xmm0, shock = %rdx
   (tiny is a floating-point argument, so integer arguments are
    rdi, rsi, rdx in order; shock is the 3rd integer argument). */
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lhalf(%rip), %xmm8         /* 0.5 */
    movsd   .Ltenth(%rip), %xmm9        /* 0.1 */
    movq    .Labsmask(%rip), %xmm10     /* abs mask */

    movq    %rsi, %r10                  /* r10 = q + 56*i, i = 0 */
    movq    %rdx, %rcx                  /* rcx = shock */

.Lloop:
    /* ---- ii = i-1 : seed minp / minc ---- */
    movsd   32(%r10), %xmm4             /* minp = P(i-1) */
    movsd   40(%r10), %xmm5             /* GAMC(i-1) */
    mulsd   32(%r10), %xmm5             /* gam * P */
    movsd   0(%r10), %xmm6              /* RHO(i-1) */
    maxsd   %xmm0, %xmm6                /* max(rho, tiny) */
    divsd   %xmm6, %xmm5
    sqrtsd  %xmm5, %xmm5                /* minc = c(i-1) */

    /* ---- ii = i ---- */
    minsd   88(%r10), %xmm4
    movsd   96(%r10), %xmm6
    mulsd   88(%r10), %xmm6
    movsd   56(%r10), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm5

    /* ---- ii = i+1 ---- */
    minsd   144(%r10), %xmm4
    movsd   152(%r10), %xmm6
    mulsd   144(%r10), %xmm6
    movsd   112(%r10), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm5

    /* divv = 0.5*(vx(i+1) - vx(i-1)) */
    movsd   120(%r10), %xmm1
    subsd   8(%r10), %xmm1
    mulsd   %xmm8, %xmm1

    /* gradp = |0.5*(P(i+1) - P(i-1))| */
    movsd   144(%r10), %xmm2
    subsd   32(%r10), %xmm2
    mulsd   %xmm8, %xmm2
    andpd   %xmm10, %xmm2

    /* cond1: gradp >= 0.5*minp */
    movsd   %xmm4, %xmm6
    mulsd   %xmm8, %xmm6
    comisd  %xmm6, %xmm2
    setae   %dl                         /* CF=0 iff gradp >= 0.5*minp */

    /* cond2: -(0.1*minc) >= divv */
    movsd   %xmm5, %xmm7
    mulsd   %xmm9, %xmm7                /* t = 0.1*minc */
    pxor    %xmm6, %xmm6
    subsd   %xmm7, %xmm6                /* -t (exact, like C negation) */
    comisd  %xmm1, %xmm6                /* compare -t vs divv */
    setae   %al                         /* CF=0 iff -t >= divv */

    andb    %dl, %al
    movzbq  %al, %r8
    movq    %r8, (%rcx)

    addq    $8, %rcx
    addq    $56, %r10
    subq    $1, %rdi
    jne     .Lloop
.Ldone:
    ret

    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 4
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1
.Labsmask:
    .quad   0x7fffffffffffffff

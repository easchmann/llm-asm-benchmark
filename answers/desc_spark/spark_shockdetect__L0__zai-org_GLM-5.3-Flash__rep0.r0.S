    .text
    .p2align 4
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
   args: n = %rdi, q = %rsi, tiny = %xmm0, shock = %rcx */
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rsi, %rax                  /* rax = q + 56*i, i = 0 */
    movq    .Labsmask(%rip), %xmm3      /* abs mask (low lane) */

.Lloop:
    /* ---- ii = i-1 : seed minp / minc ---- */
    movsd   32(%rax), %xmm4             /* minp = P(i-1) */
    movsd   40(%rax), %xmm5             /* GAMC(i-1) */
    mulsd   32(%rax), %xmm5             /* gam * P */
    movsd   (%rax), %xmm6               /* RHO(i-1) */
    maxsd   %xmm0, %xmm6                /* max(rho, tiny) */
    divsd   %xmm6, %xmm5
    sqrtsd  %xmm5, %xmm5                /* minc = c(i-1) */

    /* ---- ii = i ---- */
    minsd   88(%rax), %xmm4
    movsd   96(%rax), %xmm6
    mulsd   88(%rax), %xmm6
    movsd   56(%rax), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm5

    /* ---- ii = i+1 ---- */
    minsd   144(%rax), %xmm4
    movsd   152(%rax), %xmm6
    mulsd   144(%rax), %xmm6
    movsd   112(%rax), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm5

    /* divv = 0.5*(vx(i+1) - vx(i-1)) */
    movsd   120(%rax), %xmm1
    subsd   8(%rax), %xmm1
    mulsd   .Lhalf(%rip), %xmm1

    /* gradp = |0.5*(P(i+1) - P(i-1))| */
    movsd   144(%rax), %xmm2
    subsd   32(%rax), %xmm2
    mulsd   .Lhalf(%rip), %xmm2
    andpd   %xmm3, %xmm2

    /* cond1: gradp >= 0.5*minp */
    movsd   %xmm4, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    comisd  %xmm6, %xmm2
    setae   %dl

    /* cond2: -(0.1*minc) >= divv */
    movsd   %xmm5, %xmm7
    mulsd   .Ltenth(%rip), %xmm7        /* t = 0.1*minc */
    pxor    %xmm6, %xmm6
    subsd   %xmm7, %xmm6                /* -t (exact, like C negation) */
    comisd  %xmm1, %xmm6                /* compare -t vs divv */
    setae   %al                         /* CF=0 iff -t >= divv */

    andb    %dl, %al
    movzbq  %al, %r8
    movq    %r8, (%rcx)

    addq    $8, %rcx
    addq    $56, %rax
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

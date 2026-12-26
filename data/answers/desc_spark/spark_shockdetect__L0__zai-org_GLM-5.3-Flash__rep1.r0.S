/*
 * spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V AMD64: n -> %rdi, q -> %rsi, tiny -> %xmm0, shock -> %rdx
 *
 * Cell k starts at byte offset 56*(k+1) from q; fields within a cell are
 * DENS=0, VELX=8, VELY=16, VELZ=24, PRES=32, GAMC=40, RHOE=48 bytes.
 * The loop keeps %r8 = q + 56*(i+1), i.e. a pointer to the start of
 * cell i's data, so offsets from %r8 are:
 *
 *   cell i-1 : DENS -56  VELX -48  PRES -24  GAMC -16
 *   cell i   : DENS   0  VELX   8  PRES  32  GAMC  40
 *   cell i+1 : DENS  56  VELX  64  PRES  88  GAMC  96
 */

    .section .rodata
    .align 8
.Lconsts:
    .double 0.5                       /* 0.5                  */
    .double 0.1                       /* 0.1                  */
    .quad   0x8000000000000000        /* sign-mask (-0.0)     */
    .quad   0x7fffffffffffffff        /* abs-mask             */

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    testq  %rdi, %rdi
    jle    .Ldone                     /* n <= 0: nothing to do */

    /* load constants */
    leaq   .Lconsts(%rip), %rax
    movsd  0(%rax), %xmm9             /* xmm9  = 0.5      */
    movsd  8(%rax), %xmm10            /* xmm10 = 0.1      */
    movsd  16(%rax), %xmm11           /* xmm11 = sign mask */
    movsd  24(%rax), %xmm12           /* xmm12 = abs mask  */

    movq   %rdx, %r11                 /* r11 = shock output pointer  */
    movq   %rdi, %rdx                 /* rdx = loop counter (n)      */
    leaq   56(%rsi), %r8              /* r8 -> start of cell i (i=0) */

.Lloop:
    /* ---- minp: min of Q(i-1,PRES), Q(i,PRES), Q(i+1,PRES) ---- */
    movsd  -24(%r8), %xmm1            /* p(i-1) */
    movsd   32(%r8), %xmm2            /* p(i)   */
    movsd   88(%r8), %xmm3            /* p(i+1) */
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1              /* xmm1 = minp */

    /* ---- minc: min of sound speeds over i-1, i, i+1 ----
       c = sqrt( GAMC * PRES / max(DENS, tiny) )                 */
    /* sound(i-1) */
    movsd  -24(%r8), %xmm4            /* p(i-1) */
    mulsd  -16(%r8), %xmm4            /* * gam(i-1) */
    movsd  -56(%r8), %xmm5            /* rho(i-1) */
    maxsd   %xmm0, %xmm5              /* rho > tiny ? rho : tiny */
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4
    /* sound(i) */
    movsd   32(%r8), %xmm5            /* p(i) */
    mulsd   40(%r8), %xmm5            /* * gam(i) */
    movsd    0(%r8), %xmm6            /* rho(i) */
    maxsd   %xmm0, %xmm6
    divsd   %xmm6, %xmm5
    sqrtsd  %xmm5, %xmm5
    minsd   %xmm5, %xmm4
    /* sound(i+1) */
    movsd   88(%r8), %xmm5            /* p(i+1) */
    mulsd   96(%r8), %xmm5            /* * gam(i+1) */
    movsd   56(%r8), %xmm6            /* rho(i+1) */
    maxsd   %xmm0, %xmm6
    divsd   %xmm6, %xmm5
    sqrtsd  %xmm5, %xmm5
    minsd   %xmm5, %xmm4              /* xmm4 = minc */

    /* ---- divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX)) ---- */
    movsd   64(%r8), %xmm5            /* vx(i+1) */
    subsd  -48(%r8), %xmm5            /* - vx(i-1) */
    mulsd   %xmm9, %xmm5              /* xmm5 = divv */

    /* ---- gradp = |0.5 * (Q(i+1,PRES) - Q(i-1,PRES))| ---- */
    movsd   88(%r8), %xmm6            /* p(i+1) */
    subsd  -24(%r8), %xmm6            /* - p(i-1) */
    mulsd   %xmm9, %xmm6
    andpd   %xmm12, %xmm6             /* xmm6 = |gradp| */

    /* ---- test 1: gradp >= 0.5 * minp ---- */
    mulsd   %xmm9, %xmm1              /* 0.5 * minp */
    comisd  %xmm1, %xmm6              /* compare gradp with 0.5*minp */
    setae   %al                       /* al = (gradp >= 0.5*minp) */

    /* ---- test 2: -(0.1 * minc) >= divv ---- */
    mulsd   %xmm10, %xmm4             /* 0.1 * minc */
    xorpd   %xmm11, %xmm4             /* -(0.1 * minc) */
    comisd  %xmm5, %xmm4              /* compare -(0.1*minc) with divv */
    setae   %cl                       /* cl = (-(0.1*minc) >= divv) */

    andb    %cl, %al
    movzbl  %al, %eax
    movq    %rax, (%r11)              /* shock[i] = test1 && test2 */

    addq    $56, %r8                  /* advance cell pointer     */
    addq    $8, %r11                  /* advance shock pointer    */
    decq    %rdx
    jne     .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

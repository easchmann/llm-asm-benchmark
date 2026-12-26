/* spark_shockdetect: x86-64 SysV implementation
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * Args (SysV classification):
 *   rdi = n
 *   rsi = q
 *   xmm0 = tiny
 *   rdx = shock
 */

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5
.Ltenth:
        .double 0.1
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:
        .quad 0x8000000000000000, 0x8000000000000000

        .text
        .globl spark_shockdetect
        .type spark_shockdetect, @function
spark_shockdetect:
        /* preserve tiny and useful constants in registers not touched in loop */
        movsd   %xmm0, %xmm14          /* xmm14 = tiny */
        movsd   .Lhalf(%rip), %xmm13   /* xmm13 = 0.5 */
        movsd   .Ltenth(%rip), %xmm12  /* xmm12 = 0.1 */

        /* r9 = pointer to cell i's base; initially i = 0 -> q + 56 */
        leaq    56(%rsi), %r9

        xorq    %r10, %r10             /* i = 0 */

        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        /* ---- ii = i-1 ---- */
        movsd   -56(%r9), %xmm0        /* DENS(i-1) */
        movsd   -24(%r9), %xmm1        /* PRES(i-1) */
        movsd   -16(%r9), %xmm2        /* GAMC(i-1) */
        maxsd   %xmm14, %xmm0          /* max(dens, tiny) */
        mulsd   %xmm1, %xmm2           /* gamc*pres */
        divsd   %xmm0, %xmm2           /* gamc*pres/maxdens */
        sqrtsd  %xmm2, %xmm2           /* c0 */
        movsd   %xmm2, %xmm3           /* xmm3 = c0 */
        movsd   %xmm1, %xmm4           /* xmm4 = p0 */

        /* ---- ii = i ---- */
        movsd   0(%r9), %xmm0          /* DENS(i) */
        movsd   32(%r9), %xmm1         /* PRES(i) */
        movsd   40(%r9), %xmm2         /* GAMC(i) */
        maxsd   %xmm14, %xmm0
        mulsd   %xmm1, %xmm2
        divsd   %xmm0, %xmm2
        sqrtsd  %xmm2, %xmm2           /* c1 */
        movsd   %xmm2, %xmm5           /* xmm5 = c1 */
        movsd   %xmm1, %xmm6           /* xmm6 = p1 */

        /* ---- ii = i+1 ---- */
        movsd   56(%r9), %xmm0         /* DENS(i+1) */
        movsd   88(%r9), %xmm1         /* PRES(i+1)  -> p2 */
        movsd   96(%r9), %xmm2         /* GAMC(i+1) */
        maxsd   %xmm14, %xmm0
        mulsd   %xmm1, %xmm2
        divsd   %xmm0, %xmm2
        sqrtsd  %xmm2, %xmm2           /* c2 stays in xmm2 */
        /* p2 stays in xmm1 */

        /* minp = min(p0,p1,p2) */
        movsd   %xmm4, %xmm7
        minsd   %xmm6, %xmm7
        minsd   %xmm1, %xmm7           /* xmm7 = minp */

        /* minc = min(c0,c1,c2) */
        movsd   %xmm3, %xmm8
        minsd   %xmm5, %xmm8
        minsd   %xmm2, %xmm8           /* xmm8 = minc */

        /* gradp = |0.5*(p2 - p0)| */
        movsd   %xmm1, %xmm9           /* p2 */
        subsd   %xmm4, %xmm9           /* p2 - p0 */
        mulsd   %xmm13, %xmm9          /* *0.5 */
        andpd   .Labsmask(%rip), %xmm9 /* abs */

        /* threshold_p = 0.5*minp */
        mulsd   %xmm13, %xmm7

        /* cond1 = gradp >= threshold_p */
        xorl    %eax, %eax
        ucomisd %xmm7, %xmm9
        setae   %al

        /* divv = 0.5*(VELX(i+1) - VELX(i-1)) */
        movsd   64(%r9), %xmm10        /* VELX(i+1) */
        subsd   -48(%r9), %xmm10       /* - VELX(i-1) */
        mulsd   %xmm13, %xmm10         /* *0.5 -> divv */

        /* threshold_c = -(0.1*minc) */
        mulsd   %xmm12, %xmm8
        xorpd   .Lsignmask(%rip), %xmm8

        /* cond2 = threshold_c >= divv */
        xorl    %ecx, %ecx
        ucomisd %xmm10, %xmm8
        setae   %cl

        andl    %ecx, %eax
        movq    %rax, (%rdx)

        addq    $56, %r9
        addq    $8, %rdx
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lloop

.Ldone:
        ret
        .size spark_shockdetect, .-spark_shockdetect

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * q holds cells -1 .. n, 7 doubles per cell, in this order:
 *   0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *   4 pressure, 5 gamma, 6 internal energy
 * Value v of cell i is at q[7*(i+1)+v], so cell i has base address q+56*(i+1).
 *
 * Register map:
 *   rdi          n (loop counter)
 *   rsi          q  (base, never changed)
 *   rdx          shock (walking write pointer)
 *   rcx          &cell[i+1] (walking read pointer)
 *   xmm0, xmm1   temporaries
 *   xmm2         0.5        xmm3 0.1      xmm4 |x| mask      xmm5 tiny
 *   xmm6/7/8     c[i-1] c[i] c[i+1]
 *   xmm9/10/11   p[i-1] p[i] p[i+1]
 *   xmm12/13/14  u[i-1] u[i] u[i+1]
 *
 * The condition "-(0.1*cmin) >= div" is evaluated as the exactly equivalent
 * "0.1*cmin <= 0.5*(u[i-1] - u[i+1])" (the negation is exact), so no
 * explicit sign flip is needed.
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* Load rho/u/p/gamma of one cell at \base and compute
   \creg = sqrt(gamma * p / max(rho, tiny)).
   Clobbers xmm0, xmm1. */
        .macro  load_cell base, creg, preg, ureg
        movsd   0(\base), %xmm0              /* rho                       */
        maxsd   %xmm5, %xmm0                 /* max(rho, tiny)            */
        movsd   8(\base), \ureg              /* x-velocity u              */
        movsd   32(\base), \preg             /* pressure p                */
        movsd   40(\base), %xmm1             /* gamma                     */
        mulsd   \preg, %xmm1                 /* gamma * p                 */
        divsd   %xmm0, %xmm1                 /* gamma*p / max(rho, tiny)  */
        sqrtsd  %xmm1, \creg                 /* c                         */
        .endm

spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Lreturn

        movsd   %xmm0, %xmm5                 /* xmm5 = tiny               */

        movabsq $0x3FE0000000000000, %rax    /* 0.5                       */
        movq    %rax, %xmm2
        movabsq $0x3FB999999999999A, %rax    /* 0.1                       */
        movq    %rax, %xmm3
        movabsq $0x7FFFFFFFFFFFFFFF, %rax    /* absolute value mask       */
        movq    %rax, %xmm4

        load_cell %rsi, %xmm6, %xmm9, %xmm12         /* cell -1           */
        leaq    56(%rsi), %rax
        load_cell %rax, %xmm7, %xmm10, %xmm13        /* cell  0           */
        leaq    112(%rsi), %rcx                      /* &cell  1          */

.Lloop:
        load_cell %rcx, %xmm8, %xmm11, %xmm14        /* cell i+1          */

        /* ---- -(0.1*cmin) >= div   <=>   0.1*cmin <= 0.5*(u[i-1]-u[i+1]) */
        movapd  %xmm6, %xmm0                 /* cmin =                */
        minsd   %xmm7, %xmm0                 /*  min(c[i-1], c[i],    */
        minsd   %xmm8, %xmm0                 /*        c[i+1])        */
        mulsd   %xmm3, %xmm0                 /* t = 0.1 * cmin        */

        movapd  %xmm12, %xmm1
        subsd   %xmm14, %xmm1                /* u[i-1] - u[i+1]       */
        mulsd   %xmm2, %xmm1                 /* 0.5 * (...), = -div   */
        ucomisd %xmm0, %xmm1                 /* 0.5*(u[i-1]-u[i+1])   */
        setae   %r9b                         /*   >= 0.1*cmin ?       */

        /* ---- grad >= 0.5*pmin */
        movapd  %xmm11, %xmm0
        subsd   %xmm9, %xmm0                 /* p[i+1] - p[i-1]       */
        mulsd   %xmm2, %xmm0                 /* 0.5 * ...             */
        andpd   %xmm4, %xmm0                 /* grad = |0.5*(...)|    */

        movapd  %xmm9, %xmm1                 /* pmin =                */
        minsd   %xmm10, %xmm1                /*  min(p[i-1], p[i],    */
        minsd   %xmm11, %xmm1                /*        p[i+1])        */
        mulsd   %xmm2, %xmm1                 /* 0.5 * pmin            */
        ucomisd %xmm1, %xmm0                 /* grad >= 0.5*pmin ?    */
        setae   %r8b

        andb    %r9b, %r8b
        movzbl  %r8b, %r8d
        movq    %r8, (%rdx)                  /* shock[i] = 0 or 1     */

        /* push the three-cell window forward */
        movapd  %xmm7, %xmm6                 /* c[i]   -> c[i-1]      */
        movapd  %xmm8, %xmm7                 /* c[i+1] -> c[i]        */
        movapd  %xmm10, %xmm9                /* p[i]   -> p[i-1]      */
        movapd  %xmm11, %xmm10               /* p[i+1] -> p[i]        */
        movapd  %xmm13, %xmm12               /* u[i]   -> u[i-1]      */
        movapd  %xmm14, %xmm13               /* u[i+1] -> u[i]        */

        addq    $56, %rcx                    /* next cell i+1         */
        addq    $8, %rdx                     /* next shock[i]         */
        decq    %rdi
        jne     .Lloop

.Lreturn:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .note.GNU-stack,"",@progbits

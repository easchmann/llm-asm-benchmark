    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   %rdi = n, %rsi = q, %xmm0 = tiny, %rdx = shock
 *
 * NOTE: `tiny` is floating-point, so it does not consume an integer
 * argument slot; `shock`, the third integer/pointer argument, arrives
 * in %rdx.  (Using %rcx here was the bug in the previous version.)
 *
 * Cell j of q starts at byte offset 56*(j+1); within a cell:
 *   +0 density, +8 x-velocity, +32 pressure, +40 gamma
 *
 * %rsi walks as a pointer to cell i-1 (so p[i-1] is at +32, u[i-1] at +8,
 * cell i at +56, cell i+1 at +112).
 *
 * Register usage:
 *   %xmm0      tiny
 *   %xmm2      c[i-1]
 *   %xmm3      c[i]
 *   %xmm4      c[i+1] (recomputed each iteration)
 *   %xmm5      0.5
 *   %xmm6      0.1
 *   %xmm7-%xmm11 temporaries
 *   %r10       iteration counter
 */
spark_shockdetect:
        vmovsd  .LC05(%rip), %xmm5          /* 0.5 */
        vmovsd  .LC01(%rip), %xmm6          /* 0.1 */

        /* c[-1] = sqrt(gamma[-1]*p[-1] / max(rho[-1], tiny)) */
        vmovsd  (%rsi), %xmm1               /* rho[-1] */
        vmaxsd  %xmm0, %xmm1, %xmm1         /* max(rho, tiny) */
        vmovsd  40(%rsi), %xmm2             /* gamma[-1] */
        vmulsd  32(%rsi), %xmm2, %xmm2      /* gamma * p */
        vdivsd  %xmm1, %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm2         /* c[-1] */

        /* c[0] (cell 0 at %rsi+56) */
        vmovsd  56(%rsi), %xmm1             /* rho[0] */
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  96(%rsi), %xmm3             /* gamma[0] */
        vmulsd  88(%rsi), %xmm3, %xmm3      /* gamma * p */
        vdivsd  %xmm1, %xmm3, %xmm3
        vsqrtsd %xmm3, %xmm3, %xmm3         /* c[0] */

        mov     %rdi, %r10                  /* loop counter = n */
1:
        /* c[i+1] (cell i+1 at %rsi+112) */
        vmovsd  112(%rsi), %xmm4            /* rho[i+1] */
        vmaxsd  %xmm0, %xmm4, %xmm4
        vmovsd  152(%rsi), %xmm11           /* gamma[i+1] */
        vmulsd  144(%rsi), %xmm11, %xmm11   /* gamma * p */
        vdivsd  %xmm4, %xmm11, %xmm11
        vsqrtsd %xmm11, %xmm11, %xmm4       /* c[i+1] */

        /* --- first condition: grad >= 0.5 * pmin --- */
        vmovsd  32(%rsi), %xmm7             /* p[i-1] */
        vminsd  88(%rsi), %xmm7, %xmm7      /* min with p[i] */
        vminsd  144(%rsi), %xmm7, %xmm7     /* -> pmin */
        vmulsd  %xmm5, %xmm7, %xmm7         /* 0.5 * pmin */

        vmovsd  144(%rsi), %xmm8            /* p[i+1] */
        vsubsd  32(%rsi), %xmm8, %xmm8      /* p[i+1] - p[i-1] */
        vmulsd  %xmm5, %xmm8, %xmm8         /* * 0.5 */
        vandpd  .Labs(%rip), %xmm8, %xmm8   /* grad = |...| */

        comisd  %xmm7, %xmm8                /* grad >= 0.5*pmin ? */
        jae     2f
        jmp     4f

2:
        /* --- second condition: -(0.1 * cmin) >= div --- */
        vminsd  %xmm3, %xmm2, %xmm10        /* min(c[i-1], c[i]) */
        vminsd  %xmm4, %xmm10, %xmm10       /* cmin */
        vmulsd  %xmm6, %xmm10, %xmm10       /* 0.1 * cmin */
        vandpd  .Lneg(%rip), %xmm10, %xmm10 /* -(0.1 * cmin) */

        vmovsd  120(%rsi), %xmm9            /* u[i+1] */
        vsubsd  8(%rsi), %xmm9, %xmm9       /* u[i+1] - u[i-1] */
        vmulsd  %xmm5, %xmm9, %xmm9         /* div = 0.5 * (...) */

        comisd  %xmm9, %xmm10               /* -(0.1*cmin) >= div ? */
        jae     3f
        jmp     4f

3:
        movq    $1, (%rdx)
        jmp     5f
4:
        movq    $0, (%rdx)
5:
        add     $8, %rdx                    /* next shock element */
        add     $56, %rsi                   /* advance cell pointer */
        vmovapd %xmm3, %xmm2                /* c[i-1] <- c[i] */
        vmovapd %xmm4, %xmm3                /* c[i]   <- c[i+1] */
        dec     %r10
        jnz     1b

        ret
        .size   spark_shockdetect, . - spark_shockdetect

        .section .rodata
        .align 16
.LC05:  .double 0.5
.LC01:  .double 0.1
.Labs:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lneg:  .quad 0x8000000000000000, 0x8000000000000000

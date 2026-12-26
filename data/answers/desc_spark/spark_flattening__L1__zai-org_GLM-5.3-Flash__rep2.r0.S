/* spark_flattening(n, q, flat) - shock flattening detector.

   void spark_flattening(long n, const double *q, double *flat)

   Cell value v of cell i is q[8*(7*(i+3)+v)].
   p -> v=4, u -> v=1, gamma -> v=5.

   Register usage:
     r9               : byte pointer to base of current cell j (q + 56*(j+3))
     rcx              : i
     xmm0             : running minimum m
     xmm1..xmm8,10-12 : scratch
     xmm9             : |abs| mask
     xmm13            : (0.85 - 0.75) as computed in double precision
     xmm14            : (0.75 - 0.25) as computed in double precision
*/

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

.macro FSTEP
    movsd  xmm1, [r9+88]                 /* p[j+1] */
    movsd  xmm2, [r9-24]                 /* p[j-1] */
    movsd  xmm3, [r9+144]                /* p[j+2] */
    movsd  xmm4, [r9-80]                 /* p[j-2] */
    movsd  xmm5, [r9+64]                 /* u[j+1] */
    movsd  xmm6, [r9-48]                 /* u[j-1] */
    movsd  xmm7, [r9+40]                 /* gamma[j] */
    movsd  xmm8, [r9+32]                 /* p[j]   */
    subsd  xmm1, xmm2                    /* p[j+1]-p[j-1] */
    subsd  xmm3, xmm4                    /* p[j+2]-p[j-2] */
    andpd  xmm1, xmm9                    /* d1 = |p[j+1]-p[j-1]| */
    andpd  xmm3, xmm9                    /* d2 = |p[j+2]-p[j-2]| */
    mulsd  xmm7, xmm8                    /* gamma[j]*p[j] */
    movapd xmm12, xmm1
    movapd xmm11, xmm1
    maxsd  xmm3, [rip+LCeps]             /* max(d2, 1e-99) */
    divsd  xmm12, xmm3                   /* beta = d1 / max(d2, 1e-99) */
    divsd  xmm11, xmm7                   /* z = d1 / (gamma[j]*p[j]) */
    movsd  xmm10, [rip+LC0p85]
    subsd  xmm10, xmm12                  /* 0.85 - beta */
    divsd  xmm10, xmm13                  /* / (0.85 - 0.75) */
    minsd  xmm10, [rip+LCones]           /* min(1, .) */
    maxsd  xmm10, [rip+LCzero]           /* f = max(0, min(1, .)) */
    comisd xmm5, xmm6
    jae    9f                            /* u[j+1] >= u[j-1]  ->  f = 1,
                                            and min(m, 1) == m, so skip */
    movsd  xmm2, [rip+LC0p75]
    subsd  xmm2, xmm11                   /* 0.75 - z */
    divsd  xmm2, xmm14                   /* / (0.75 - 0.25) */
    minsd  xmm2, [rip+LCones]            /* min(1, .) */
    maxsd  xmm2, [rip+LCzero]            /* max(0, min(1, .)) */
    maxsd  xmm10, xmm2                   /* f = max(f, f_vel) */
    minsd  xmm0, xmm10                   /* m = min(m, f) */
9:
    add    r9, 56                        /* advance to next j cell */
.endm

spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */

    movapd xmm9,  [rip+LCabs]            /* absolute-value mask */
    movsd  xmm13, [rip+LC0p85]
    movsd  xmm12, [rip+LC0p75]
    subsd  xmm13, xmm12                  /* xmm13 = (0.85 - 0.75) */
    movapd xmm14, xmm12
    subsd  xmm14, [rip+LC0p25]           /* xmm14 = (0.75 - 0.25) */

    lea    r9,  [rsi+112]                /* r9 = q + 56*(i+2) for i = 0
                                            (base of cell j = i-1) */
    xor    ecx, ecx                      /* i = 0 */
.Louter:
    movsd  xmm0, [rip+LCones]            /* m = 1 */
    FSTEP                                 /* j = i-1 */
    FSTEP                                 /* j = i   */
    FSTEP                                 /* j = i+1 */
    movsd  [rdx+rcx*8], xmm0             /* flat[i] = m */
    sub    r9, 112                       /* r9 = q + 56*((i+1)+2) */
    add    rcx, 1
    cmp    rcx, rdi
    jb     .Louter
    ret

    .size spark_flattening, . - spark_flattening

    .section .rodata
    .align 16
LCabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
LC0p85:
    .double 0.85
LC0p75:
    .double 0.75
LC0p25:
    .double 0.25
LCones:
    .double 1.0
LCzero:
    .double 0.0
LCeps:
    .double 1e-99

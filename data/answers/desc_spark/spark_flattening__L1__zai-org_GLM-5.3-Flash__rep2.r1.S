/* spark_flattening(n, q, flat) - shock flattening detector.

   void spark_flattening(long n, const double *q, double *flat)

   Cell value v of cell i is q[8*(7*(i+3)+v)].
   p -> v=4, u -> v=1, gamma -> v=5.  Cell stride = 56 bytes.

   Register usage:
     %r9              : byte pointer to base of current cell j (q + 56*(j+3))
     %rcx             : i
     %xmm0            : running minimum m
     %xmm1..%xmm8     : scratch
     %xmm9            : |abs| mask
     %xmm10, %xmm11, %xmm12 : scratch
     %xmm13           : (0.85 - 0.75) as computed in double precision
     %xmm14           : (0.75 - 0.25) as computed in double precision
*/

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

.macro FSTEP
    movsd   88(%r9), %xmm1          /* p[j+1] */
    movsd   -24(%r9), %xmm2         /* p[j-1] */
    movsd   144(%r9), %xmm3         /* p[j+2] */
    movsd   -80(%r9), %xmm4         /* p[j-2] */
    movsd   64(%r9), %xmm5          /* u[j+1] */
    movsd   -48(%r9), %xmm6         /* u[j-1] */
    movsd   40(%r9), %xmm7          /* gamma[j] */
    movsd   32(%r9), %xmm8          /* p[j]   */
    subsd   %xmm2, %xmm1            /* p[j+1]-p[j-1] */
    subsd   %xmm4, %xmm3            /* p[j+2]-p[j-2] */
    andpd   %xmm9, %xmm1            /* d1 = |p[j+1]-p[j-1]| */
    andpd   %xmm9, %xmm3            /* d2 = |p[j+2]-p[j-2]| */
    mulsd   %xmm8, %xmm7            /* gamma[j]*p[j] */
    movapd  %xmm1, %xmm12
    movapd  %xmm1, %xmm11
    maxsd   LCeps(%rip), %xmm3      /* max(d2, 1e-99) */
    divsd   %xmm3, %xmm12           /* beta = d1 / max(d2, 1e-99) */
    divsd   %xmm7, %xmm11           /* z = d1 / (gamma[j]*p[j]) */
    movsd   LC0p85(%rip), %xmm10
    subsd   %xmm12, %xmm10          /* 0.85 - beta */
    divsd   %xmm13, %xmm10          /* / (0.85 - 0.75) */
    minsd   LCones(%rip), %xmm10    /* min(1, .) */
    maxsd   LCzero(%rip), %xmm10    /* f = max(0, min(1, .)) */
    comisd  %xmm6, %xmm5
    jae     9f                      /* u[j+1] >= u[j-1]  ->  f = 1,
                                       and min(m, 1) == m, so skip */
    movsd   LC0p75(%rip), %xmm2
    subsd   %xmm11, %xmm2           /* 0.75 - z */
    divsd   %xmm14, %xmm2           /* / (0.75 - 0.25) */
    minsd   LCones(%rip), %xmm2     /* min(1, .) */
    maxsd   LCzero(%rip), %xmm2     /* max(0, min(1, .)) */
    maxsd   %xmm2, %xmm10           /* f = max(f, f_vel) */
    minsd   %xmm10, %xmm0           /* m = min(m, f) */
9:
    addq    $56, %r9                /* advance to next j cell */
.endm

spark_flattening:
    /* %rdi = n, %rsi = q, %rdx = flat */

    movapd  LCabs(%rip), %xmm9      /* absolute-value mask */
    movsd   LC0p85(%rip), %xmm13
    movsd   LC0p75(%rip), %xmm12
    subsd   %xmm12, %xmm13          /* %xmm13 = (0.85 - 0.75) */
    movapd  %xmm12, %xmm14
    subsd   LC0p25(%rip), %xmm14    /* %xmm14 = (0.75 - 0.25) */

    lea     112(%rsi), %r9          /* %r9 = q + 56*(i+2) for i = 0
                                       (base of cell j = i-1) */
    xorl    %ecx, %ecx              /* i = 0 */
.Louter:
    movsd   LCones(%rip), %xmm0     /* m = 1 */
    FSTEP                            /* j = i-1 */
    FSTEP                            /* j = i   */
    FSTEP                            /* j = i+1 */
    movsd   %xmm0, (%rdx,%rcx,8)    /* flat[i] = m */
    subq    $112, %r9               /* %r9 = q + 56*((i+1)+2) */
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Louter
    ret

    .size spark_flattening, . - spark_flattening

    .section .rodata
    .balign 16
LCabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .balign 8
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

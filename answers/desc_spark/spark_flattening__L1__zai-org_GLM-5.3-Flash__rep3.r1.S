/* spark_flattening - flattening detector for a 1D finite-volume scheme.  */
/*                                                                       */
/* void spark_flattening(long n, const double *q, double *flat)           */
/*                                                                       */
/* System V AMD64 ABI: rdi = n, rsi = q, rdx = flat.                      */
/* q: n+6 cells (indices -3 .. n+2), 7 doubles per cell:                 */
/*    0 = density, 1 = x-velocity, 2 = y-velocity, 3 = z-velocity,       */
/*    4 = pressure, 5 = gamma, 6 = internal energy.                      */
/*    Field v of cell k is located at byte offset 56*k + 168 + 8*v in q. */
/*                                                                       */
/* The outer loop keeps rcx = q + 56*i + 32, which is also the r9 base   */
/* used for j = i-1.  With that base (j = i-1) the byte offsets of the   */
/* quantities read in one inner iteration are:                           */
/*                                                                       */
/*   p[j-2]  : 0      p[j-1] : 56     p[j] : 112    p[j+1] : 168         */
/*   p[j+2]  : 224                                                      */
/*   u[j-1]  : 88     u[j+1] : 200    gamma[j] : 176                     */
/*                                                                       */
/* r9 advances by 56 bytes per inner iteration (j -> j+1).               */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .p2align 4
spark_flattening:
    /* rcx = q + 56*i + 32, starting at i = 0  ->  q + 32 */
    leaq    32(%rsi), %rcx

.Louter_loop:                           /* runs once per cell i */
    vmovsd  .Lc_one(%rip), %xmm7        /* m = 1.0 */
    movq    %rcx, %r9                   /* r9 = base for j = i-1 */
    movl    $3, %eax                    /* three inner iterations */

.Linner_loop:                           /* j = i-1, i, i+1 */
    /* d1 = fabs(p[j+1] - p[j-1]) */
    vmovsd  168(%r9), %xmm0
    vmovsd  56(%r9), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vandpd  .Lc_abs(%rip), %xmm0, %xmm0 /* xmm0 = d1 */

    /* d2 = p[j+2] - p[j-2] */
    vmovsd  224(%r9), %xmm3
    vsubsd  (%r9), %xmm3, %xmm3         /* xmm3 = d2 (signed) */

    /* divisor = max(d2, 1e-99) */
    vmovsd  .Lc_eps(%rip), %xmm4
    vmaxsd  %xmm4, %xmm3, %xmm3         /* xmm3 = max(d2, 1e-99) */

    /* beta = d1 / max(d2, 1e-99) */
    vdivsd  %xmm3, %xmm0, %xmm2         /* xmm2 = beta */

    /* z = d1 / (gamma[j] * p[j]) */
    vmovsd  176(%r9), %xmm5             /* gamma[j] */
    vmulsd  112(%r9), %xmm5, %xmm5      /* gamma[j] * p[j] */
    vdivsd  %xmm5, %xmm0, %xmm3         /* xmm3 = z */

    /* f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    vmovsd  .Lc_085(%rip), %xmm6
    vsubsd  %xmm2, %xmm6, %xmm6         /* 0.85 - beta */
    vdivsd  .Lc_010(%rip), %xmm6, %xmm6 /* divide by 0.10 */
    vminsd  .Lc_one(%rip), %xmm6, %xmm6 /* min with 1 */
    vmaxsd  .Lc_zero(%rip), %xmm6, %xmm6 /* max with 0 -> xmm6 = f */

    /* if u[j+1] < u[j-1]:
     *     f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
     *     m = min(m, f)
     * else:
     *     f = 1, and min(m, 1) = m since m <= 1 always,
     *     so nothing needs to be done.                        */
    vmovsd  200(%r9), %xmm1             /* u[j+1] */
    vcomisd 88(%r9), %xmm1              /* compare with u[j-1] */
    jnb     .Lnext_j                    /* u[j+1] >= u[j-1] -> f = 1 path */

    vmovsd  .Lc_075(%rip), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4         /* 0.75 - z */
    vdivsd  .Lc_050(%rip), %xmm4, %xmm4 /* divide by 0.50 */
    vminsd  .Lc_one(%rip), %xmm4, %xmm4 /* min with 1 */
    vmaxsd  %xmm4, %xmm6, %xmm6         /* f = max(f, z-based term) */
    vminsd  %xmm6, %xmm7, %xmm7         /* m = min(m, f) */

.Lnext_j:
    addq    $56, %r9
    decl    %eax
    jnz     .Linner_loop

    /* flat[i] = m */
    vmovsd  %xmm7, (%rdx)
    addq    $8, %rdx

    /* advance base pointer: q + 56*i + 32  ->  q + 56*(i+1) + 32 */
    addq    $56, %rcx
    decq    %rdi
    jnz     .Louter_loop

    ret
.Lend_spark_flattening:
    .size   spark_flattening, .Lend_spark_flattening - spark_flattening

    .section .rodata
    .p2align 4
.Lc_one:    .double 1.0
.Lc_zero:   .double 0.0
.Lc_010:    .double 0.10        /* 0.85 - 0.75 */
.Lc_050:    .double 0.50        /* 0.75 - 0.25 */
.Lc_075:    .double 0.75
.Lc_085:    .double 0.85
.Lc_eps:    .double 1e-99
    .p2align 4
.Lc_abs:    .quad 0x7fffffffffffffff   /* absolute-value mask */
            .quad 0

/* void spark_flattening(long n, const double *q, double *flat)
 *
 * rdi = n (>= 1), rsi = q, rdx = flat
 *
 * q cell layout: 7 doubles (56 bytes) per cell.
 *   field offsets: density 0, u (x-vel) 8, v 16, w 24, p 32, gamma 40, ie 48
 * cell i (numbered -3..n+2) starts at q + 56*(i+3).
 *
 * For each output cell i we examine j = i-1, i, i+1:
 *   d1   = |p[j+1] - p[j-1]|
 *   d2   = |p[j+2] - p[j-2]|
 *   beta = d1 / max(d2, 1e-99)
 *   z    = d1 / (gamma[j]*p[j])
 *   f    = max(0, min(1, (0.85-beta)/(0.85-0.75)))
 *   if u[j+1] < u[j-1]: f = max(f, min(1, (0.75-z)/(0.75-0.25)))
 *   else:               f = 1
 *   m = min(m, f)
 * flat[i] = m
 *
 * Note: in the "else" case f=1, so min(m,f)=m and nothing needs to be done.
 * Pure SSE2, no calls, all xmm registers are caller-saved.
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* one neighborhood j; offsets are relative to %r8 (cell i base) */
.macro JCOMP pjm2, pjm1, pj, pjp1, pjp2, gam, ujm1, ujp1, tag
    /* d1 = |p[j+1] - p[j-1]| */
    movsd   \pjp1(%r8), %xmm0
    subsd   \pjm1(%r8), %xmm0
    andpd   %xmm8, %xmm0                /* xmm0 = d1 */

    /* d2 = max(|p[j+2] - p[j-2]|, 1e-99) */
    movsd   \pjp2(%r8), %xmm1
    subsd   \pjm2(%r8), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm12, %xmm1               /* xmm1 = max(d2, 1e-99) */

    /* beta = d1/d2 ; f1 = clamp01((0.85-beta)/(0.85-0.75)) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                /* beta */
    movapd  %xmm11, %xmm3               /* 0.85 */
    subsd   %xmm2, %xmm3
    divsd   %xmm14, %xmm3               /* /(0.85-0.75) */
    minsd   %xmm13, %xmm3               /* min(..., 1) */
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3                /* max(..., 0)  -> f1 */

    /* if u[j+1] >= u[j-1]: f = 1, m unchanged -> skip */
    movsd   \ujp1(%r8), %xmm5
    ucomisd \ujm1(%r8), %xmm5
    jae     .Lskip\tag

    /* z = d1/(gamma*p); f = max(f1, min(1, (0.75-z)/(0.75-0.25))) */
    movsd   \gam(%r8), %xmm6
    mulsd   \pj(%r8), %xmm6             /* gamma[j]*p[j] */
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7                /* z */
    movapd  %xmm10, %xmm6               /* 0.75 */
    subsd   %xmm7, %xmm6
    divsd   %xmm9, %xmm6                /* /(0.75-0.25) = /0.5 */
    minsd   %xmm13, %xmm6               /* min(..., 1) */
    maxsd   %xmm6, %xmm3                /* f = max(f1, f2) */
    minsd   %xmm3, %xmm15               /* m = min(m, f) */
.Lskip\tag:
.endm

spark_flattening:
    /* constants in registers */
    movsd   .Lone(%rip), %xmm13         /* 1.0 */
    movsd   .Ltiny(%rip), %xmm12        /* 1e-99 */
    movsd   .Lc085(%rip), %xmm11        /* 0.85 */
    movsd   .Lc075(%rip), %xmm10        /* 0.75 */
    movsd   .Lchalf(%rip), %xmm9        /* 0.5 (== 0.75-0.25 exactly) */
    movapd  .Labsmask(%rip), %xmm8      /* 0x7fff... abs mask */
    movapd  %xmm11, %xmm14
    subsd   %xmm10, %xmm14              /* 0.85-0.75, exact double constant */

    leaq    168(%rsi), %r8              /* r8 = q + 56*(i+3), i = 0 */
    movq    %rdi, %rcx                  /* trip count, n >= 1 */

.Lcell_loop:
    movapd  %xmm13, %xmm15              /* m = 1 */

    /* j = i-1 */
    JCOMP   -136, -80, -24,  32,  88, -16, -104,   8, 0
    /* j = i   */
    JCOMP    -80, -24,  32,  88, 144,  40,  -48,  64, 1
    /* j = i+1 */
    JCOMP    -24,  32,  88, 144, 200,  96,    8, 120, 2

    movsd   %xmm15, (%rdx)              /* flat[i] = m */
    addq    $56, %r8                    /* next cell */
    addq    $8, %rdx
    subq    $1, %rcx
    jne     .Lcell_loop
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .balign 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .balign 8
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lchalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

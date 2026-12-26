/*
 * spark_flattening -- gas/AT&T, x86-64 Linux, System V ABI
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q: cells -3 .. n+2, 7 doubles per cell in order
 *    (density, vx, vy, vz, pressure, gamma, internal energy).
 *    Byte address of cell j's density = q + 56*j.
 *    Relative to B = q + 56*j:
 *       p(j-2)   = B +  88        p(j-1) = B + 144
 *       p(j)     = B + 200        gamma(j) = B + 208
 *       vx(j-1)  = B + 120        vx(j+1)  = B + 232
 *       p(j+1)   = B + 256        p(j+2)   = B + 312
 *
 * For each j in {i-1, i, i+1}:
 *   d    = |p(j+1) - p(j-1)|
 *   beta = d / max(|p(j+2) - p(j-2)|, 1e-99)
 *   z    = d / (gamma(j) * p(j))
 *   if vx(j+1) < vx(j-1):
 *       a = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
 *       c = min((0.75 - z) / 0.5, 1)
 *       val(j) = max(a, c)
 *   else:
 *       val(j) = 1
 *   flat[i] = min(val(i-1), val(i), val(i+1))
 *
 * Uses only SSE2 scalar double instructions.
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .p2align 4
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    movsd   xmm8, .Lone(%rip)       /* 1.0 */
    movsd   xmm9, .Ltiny(%rip)      /* 1e-99 */
    movapd  xmm10, .Labs(%rip)      /* absolute-value mask */
    xorpd   xmm11, xmm11            /* 0.0 */

.Louter:
    movapd  xmm6, xmm8              /* running min, starts at 1.0 */
    lea     r8, [rsi - 56]          /* r8 = B(i-1) */
    mov     r9d, 3                  /* j = i-1, i, i+1 */

.Ljloop:
    /* if vx(j+1) >= vx(j-1) -> value is 1, nothing to do */
    movsd   xmm2, [r8 + 232]        /* vx(j+1) */
    comisd  xmm2, [r8 + 120]        /* compare with vx(j-1) */
    jae     .Lskip

    /* d = |p(j+1) - p(j-1)| */
    movsd   xmm0, [r8 + 256]
    subsd   xmm0, [r8 + 144]
    andpd   xmm0, xmm10             /* xmm0 = d */

    /* den = max(|p(j+2) - p(j-2)|, 1e-99) */
    movsd   xmm1, [r8 + 312]
    subsd   xmm1, [r8 + 88]
    andpd   xmm1, xmm10
    maxsd   xmm1, xmm9              /* xmm1 = denominator */

    /* beta = d / den */
    movapd  xmm4, xmm0
    divsd   xmm4, xmm1

    /* z = d / (gamma(j) * p(j)) */
    movsd   xmm1, [r8 + 208]        /* gamma(j) */
    mulsd   xmm1, [r8 + 200]        /* gamma(j) * p(j) */
    divsd   xmm0, xmm1              /* xmm0 = z */

    /* a = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1) */
    movsd   xmm3, .Lc085(%rip)
    subsd   xmm3, xmm4
    divsd   xmm3, .Ld085(%rip)      /* divisor = 0.85 - 0.75 in double */
    maxsd   xmm3, xmm11             /* a >= 0 */
    minsd   xmm3, xmm8              /* a <= 1 */

    /* c = min((0.75 - z) / 0.5, 1)  (multiply by 2 == divide by 0.5, exact) */
    movsd   xmm1, .Lc075(%rip)
    subsd   xmm1, xmm0
    addsd   xmm1, xmm1
    minsd   xmm1, xmm8              /* capped at 1 */

    /* val(j) = max(a, c); then min into running value */
    maxsd   xmm3, xmm1
    minsd   xmm6, xmm3

.Lskip:
    add     r8, 56                  /* next j */
    dec     r9d
    jne     .Ljloop

    movsd   [rdx], xmm6             /* flat[i] */
    add     rdx, 8
    add     rsi, 56                 /* advance to cell i+1 */
    dec     rdi
    jne     .Louter
    ret

    .p2align 4
.Labs:                              /* absolute-value mask (16-byte aligned) */
    .quad   0x7fffffffffffffff
    .quad   0x0
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Ld085:                             /* 0.85 - 0.75 computed in double arithmetic */
    .quad   0x3FB9999999999998

    .size spark_flattening, . - spark_flattening

    .section .note.GNU-stack, "", @progbits

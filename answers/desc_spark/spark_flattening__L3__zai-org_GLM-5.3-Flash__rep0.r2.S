/*
 * spark_flattening -- GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q: cells -3 .. n+2, 7 doubles per cell in order
 *    (density, vx, vy, vz, pressure, gamma, internal energy).
 *    Cell m's field v lives at byte offset 56*(m+3) + 8*v from q.
 *
 * For each j in {i-1, i, i+1}:
 *   d    = |p(j+1) - p(j-1)|
 *   beta = d / max(|p(j+2) - p(j-2)|, 1e-99)
 *   z    = d / (gamma(j) * p(j))
 *   if vx(j+1) < vx(j-1):
 *       a = clamp((0.85 - beta) / 0.1, 0, 1)
 *       c = min((0.75 - z) / 0.5, 1)
 *       val(j) = max(a, c)
 *   else:
 *       val(j) = 1
 *   flat[i] = min(val(i-1), val(i), val(i+1))
 *
 * Register usage:
 *   xmm3 running minimum (result for cell i)
 *   xmm4 1.0        xmm5 1e-99        xmm6 unused, kept free
 *   xmm7 0.0        xmm0-xmm2 temporaries
 *   rdi n   rsi q   rdx flat   r8 B for current j ( = q + 56*j )
 *   r9d j-loop counter
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .p2align 4
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    movsd   .Lone(%rip), %xmm4      /* 1.0 */
    movsd   .Ltiny(%rip), %xmm5     /* 1e-99 */
    movapd  .Labs(%rip), %xmm6      /* absolute-value mask */
    xorpd   %xmm7, %xmm7            /* 0.0 */

.Louter:
    movapd  %xmm4, %xmm3            /* running min starts at 1.0 */
    lea     -56(%rsi), %r8          /* r8 = B for j = i-1  (q + 56*(i-1)) */
    mov     $3, %r9d                /* j = i-1, i, i+1 */

.Ljloop:
    /* if vx(j+1) >= vx(j-1) -> value is 1, nothing to do */
    movsd   232(%r8), %xmm2         /* vx(j+1) */
    comisd  120(%r8), %xmm2         /* compare with vx(j-1) */
    jae     .Lskip

    /* d = |p(j+1) - p(j-1)| */
    movsd   256(%r8), %xmm0
    subsd   144(%r8), %xmm0
    andpd   .Labs(%rip), %xmm0      /* xmm0 = d */

    /* den = max(|p(j+2) - p(j-2)|, 1e-99) */
    movsd   312(%r8), %xmm1
    subsd   88(%r8), %xmm1
    andpd   .Labs(%rip), %xmm1
    maxsd   %xmm5, %xmm1            /* xmm1 = denominator */

    /* beta = d / den */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* z = d / (gamma(j) * p(j)) */
    movsd   208(%r8), %xmm1         /* gamma(j) */
    mulsd   200(%r8), %xmm1         /* gamma(j) * p(j) */
    divsd   %xmm1, %xmm0            /* xmm0 = z */

    /* a = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1) */
    movsd   .Lc085(%rip), %xmm1
    subsd   %xmm2, %xmm1            /* 0.85 - beta */
    divsd   .Ld085(%rip), %xmm1     /* divide by (0.85 - 0.75) in double */
    maxsd   %xmm7, %xmm1            /* a >= 0 */
    minsd   %xmm4, %xmm1            /* a <= 1 */

    /* c = min((0.75 - z) / 0.5, 1)  (doubling is exact == divide by 0.5) */
    movsd   .Lc075(%rip), %xmm2
    subsd   %xmm0, %xmm2            /* 0.75 - z */
    addsd   %xmm2, %xmm2
    minsd   %xmm4, %xmm2            /* capped at 1 */

    /* val(j) = max(a, c); fold into running minimum */
    maxsd   %xmm2, %xmm1
    minsd   %xmm1, %xmm3

.Lskip:
    add     $56, %r8                /* next j */
    dec     %r9d
    jne     .Ljloop

    movsd   %xmm3, (%rdx)           /* flat[i] */
    add     $8, %rdx
    add     $56, %rsi               /* rsi tracks q + 56*i */
    dec     %rdi
    jne     .Louter
    ret

    .p2align 3
.Labs:                              /* absolute-value mask (16-byte aligned) */
    .quad   0x7fffffffffffffff
    .quad   0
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

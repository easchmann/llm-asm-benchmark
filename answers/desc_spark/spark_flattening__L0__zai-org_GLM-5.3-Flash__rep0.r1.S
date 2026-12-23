/*
 * spark_flattening.S
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * Computes a shock-flattening coefficient for each of the n interior
 * cells.  q holds n+6 cells (indices -3 .. n+2), 7 doubles per cell:
 *   density, x-vel, y-vel, z-vel, pressure, gamma, rho*e
 * Q(i,v) = q[7*(i+3)+v], i.e. with p = q + 56*ii (byte pointer):
 *   Q(ii,v)    = p + 168 + 8*v
 *   Q(ii-2,v)  = p +  56 + 8*v      Q(ii+2,v) = p + 280 + 8*v
 *   Q(ii-1,v)  = p + 112 + 8*v      Q(ii+1,v) = p + 224 + 8*v
 *
 * Only SSE2 scalar double instructions are used.  All SSE arithmetic
 * is done register-to-register; memory is touched only with movsd
 * (which has no alignment requirement).  The velocity test is made
 * branchless with an ordered mask (cmpltsd): unordered comparisons
 * select f = 1.0, matching the C reference (NaN fails "a < b").
 * The divisor 0.85 - 0.75 is computed at runtime from the two constants
 * so it matches the rounding of the C expression exactly.
 *
 * GNU assembler, AT&T syntax, System V AMD64.  Leaf function, no calls,
 * no stack frame (only caller-saved registers are modified).
 */

    .text
    .globl  spark_flattening
    .p2align 4
spark_flattening:
    /* load constants into registers */
    movsd   .L_abs(%rip), %xmm8         /* |x| bit mask (low lane) */
    movsd   .L_one(%rip), %xmm9         /* 1.0 */
    pxor    %xmm10, %xmm10              /* 0.0 */
    movsd   .L_c085(%rip), %xmm11       /* 0.85 (numerator constant) */
    movsd   .L_c085(%rip), %xmm12
    subsd   .L_c075(%rip), %xmm12       /* 0.85 - 0.75 (exact divisor) */
    movsd   .L_c075(%rip), %xmm13       /* 0.75 (fz numerator) */
    movsd   .L_c2(%rip), %xmm14         /* 2.0 (divide by 0.75-0.25) */
    movsd   .L_tiny(%rip), %xmm15       /* 1e-99 */

    mov     %rdi, %rcx                  /* n */
    mov     %rsi, %r11                  /* q + 56*i (cell base), starts at q */
                                        /* rdx = flat, advanced by 8 each iter */
.Louter:
    movsd   %xmm9, %xmm0                /* m = 1.0 */

    lea     -56(%r11), %r8              /* p for ii = i-1 */
    mov     $3, %r10                    /* 3 iterations: ii-1 .. ii+1 */

.Lii:
    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    movsd   256(%r8), %xmm2             /* Q(ii+1,PRES): p + 224 + 32 */
    movsd   144(%r8), %xmm1             /* Q(ii-1,PRES): p + 112 + 32 */
    subsd   %xmm1, %xmm2                /* dp */
    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    movsd   312(%r8), %xmm3             /* Q(ii+2,PRES): p + 280 + 32 */
    movsd   88(%r8), %xmm1              /* Q(ii-2,PRES): p +  56 + 32 */
    subsd   %xmm1, %xmm3                /* dp2 */

    andpd   %xmm8, %xmm2                /* ad  = |dp| */
    andpd   %xmm8, %xmm3                /* ad2 = |dp2| */
    maxsd   %xmm15, %xmm3               /* ad2 = ad2 > 1e-99 ? ad2 : 1e-99 */

    /* beta = ad / ad2 ; f = (0.85 - beta) / (0.85 - 0.75) clamped [0,1] */
    movsd   %xmm2, %xmm4
    divsd   %xmm3, %xmm4                /* beta */
    movsd   %xmm11, %xmm1               /* 0.85 */
    subsd   %xmm4, %xmm1                /* 0.85 - beta */
    divsd   %xmm12, %xmm1               /* / (0.85 - 0.75) */
    minsd   %xmm9, %xmm1                /* clamp upper (f < 1 ? f : 1) */
    maxsd   %xmm10, %xmm1               /* clamp lower (f > 0 ? f : 0) */

    /* z = ad / (gamma * pressure) */
    movsd   208(%r8), %xmm5             /* Q(ii,GAMC): p + 168 + 40 */
    movsd   200(%r8), %xmm6             /* Q(ii,PRES): p + 168 + 32 */
    mulsd   %xmm6, %xmm5                /* gamma * pressure */
    movsd   %xmm2, %xmm7
    divsd   %xmm5, %xmm7                /* z */

    /* fz = (0.75 - z) / (0.75 - 0.25), clamped above by 1.0 only */
    movsd   %xmm13, %xmm6               /* 0.75 */
    subsd   %xmm7, %xmm6                /* 0.75 - z */
    mulsd   %xmm14, %xmm6               /* * 2.0 */
    minsd   %xmm9, %xmm6                /* fz = fz < 1 ? fz : 1 */

    /* candidate on the rarefaction branch: max(f, fz) */
    maxsd   %xmm6, %xmm1

    /* branchless velocity test:
       if Q(ii+1,VELX) < Q(ii-1,VELX): f = candidate
       else:                           f = 1.0
       cmpltsd is an ordered comparison: NaN yields mask 0, i.e. f = 1.0,
       which matches the C ternary. */
    movsd   232(%r8), %xmm4             /* Q(ii+1,VELX): p + 224 + 8 */
    movsd   120(%r8), %xmm7             /* Q(ii-1,VELX): p + 112 + 8 */
    cmpltsd %xmm7, %xmm4                /* mask = (vel+ < vel-) ? -1 : 0 */
    andpd   %xmm4, %xmm1                /* f = cand & mask */
    andnpd  %xmm9, %xmm4                /* ~mask & 1.0 */
    orpd    %xmm4, %xmm1                /* f |= 1.0 & ~mask */

    /* m = min(m, f) */
    minsd   %xmm1, %xmm0

    add     $56, %r8                    /* next ii */
    dec     %r10
    jne     .Lii

    /* store flat[i] */
    movsd   %xmm0, (%rdx)
    add     $56, %r11                   /* advance one cell */
    add     $8, %rdx                    /* next output element */
    dec     %rcx
    jne     .Louter

    ret

    .section .rodata
    .p2align 4
.L_abs:     .quad   0x7fffffffffffffff   /* absolute-value bit mask */
.L_tiny:    .double 1e-99
.L_c085:    .double 0.85
.L_c075:    .double 0.75
.L_c2:      .double 2.0
.L_one:     .double 1.0

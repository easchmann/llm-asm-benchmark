/*
 * spark_flattening: computes the "flattening" coefficient of the
 * FLASH/CASTRO-style shock detector for n cells from a primitive-state
 * array q with 3 guard cells on each side and 7 doubles per cell.
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat          (System V AMD64)
 *
 * Per output cell i:
 *   m = min over ii in {i-1, i, i+1} of f(ii), where
 *     dp   = Q(ii+1,PRES) - Q(ii-1,PRES)
 *     dp2  = Q(ii+2,PRES) - Q(ii-2,PRES)
 *     beta = |dp| / max(|dp2|, 1e-99)
 *     z    = |dp| / (Q(ii,GAMC) * Q(ii,PRES))
 *     f    = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
 *     if (Q(ii+1,VELX) < Q(ii-1,VELX)) f = max(f, min((0.75-z)/(0.75-0.25), 1))
 *     else                             f = 1
 *
 * Variable v of cell i lives at q + 8*(7*(i+3) + v).
 * Relative to r9 = &Q(ii, DENS) (byte offsets):
 *   PRES(ii-2) = -80   PRES(ii-1) = -24   PRES(ii) = +32
 *   PRES(ii+1) = +88   PRES(ii+2) = +144
 *   VELX(ii-1) = -48   VELX(ii+1) = +64
 *   GAMC(ii)   = +40
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .p2align 4
spark_flattening:
    /* Load constants (xmm regs are caller-saved, reload each call). */
    movsd   .Labs_mask(%rip), %xmm8     /* |x| mask */
    movsd   .Leps(%rip),      %xmm9     /* 1e-99 */
    movsd   .Lc85(%rip),      %xmm10    /* 0.85 */
    movsd   .Ld10(%rip),      %xmm11    /* 0.10 = 0.85 - 0.75 */
    movsd   .Lone(%rip),      %xmm12    /* 1.0 */
    movsd   .Lzero(%rip),     %xmm13    /* 0.0 */
    movsd   .Lc75(%rip),      %xmm14    /* 0.75 */
    movsd   .Lhalf(%rip),     %xmm15    /* 0.50 = 0.75 - 0.25 */

    movq    %rdi, %r11                  /* r11 = n (outer loop counter) */
    leaq    112(%rsi), %r8              /* r8 = &Q(i-1, DENS) with i = 0
                                           -> q + 8*7*(-1+3) = q + 112 */

.Louter:
    movaps  %xmm12, %xmm0               /* m = 1.0 */
    movq    %r8, %r9                    /* r9 = &Q(ii, DENS) for ii = i-1 */
    movl    $3, %r10d                   /* inner loop: 3 values of ii */

1:  /* ---- compute f for the cell at r9, result in xmm4 ------------------ */
    movsd   88(%r9), %xmm1              /* Q(ii+1, PRES) */
    subsd   -24(%r9), %xmm1             /* dp */
    movsd   144(%r9), %xmm2             /* Q(ii+2, PRES) */
    subsd   -80(%r9), %xmm2             /* dp2 */
    andpd   %xmm8, %xmm1                /* ad  = |dp|  */
    andpd   %xmm8, %xmm2                /* ad2 = |dp2| */
    maxsd   %xmm9, %xmm2                /* den = max(ad2, 1e-99) */
    movaps  %xmm1, %xmm5                /* keep a copy of ad */
    divsd   %xmm2, %xmm1                /* beta = ad / den */
    movsd   40(%r9), %xmm3              /* Q(ii, GAMC) */
    mulsd   32(%r9), %xmm3              /* gamma * pressure */
    divsd   %xmm3, %xmm5                /* z = ad / (gamma * pressure) */
    movsd   %xmm10, %xmm4               /* 0.85 */
    subsd   %xmm1, %xmm4                /* 0.85 - beta */
    divsd   %xmm11, %xmm4               /* (0.85 - beta) / 0.10 */
    minsd   %xmm12, %xmm4               /* f = (f < 1) ? f : 1 */
    maxsd   %xmm13, %xmm4               /* f = (f > 0) ? f : 0 */

    /* if (Q(ii+1, VELX) < Q(ii-1, VELX)) */
    movsd   64(%r9), %xmm6              /* Q(ii+1, VELX) */
    comisd  -48(%r9), %xmm6             /* compare with Q(ii-1, VELX) */
    jae     2f                          /* xmm6 >= mem -> else branch */
    jp      2f                          /* unordered   -> else branch */
    movsd   %xmm14, %xmm6               /* 0.75 */
    subsd   %xmm5, %xmm6                /* 0.75 - z */
    divsd   %xmm15, %xmm6               /* fz = (0.75 - z) / 0.50 */
    minsd   %xmm12, %xmm6               /* fz = (fz < 1) ? fz : 1 */
    maxsd   %xmm6, %xmm4                /* f = (f > fz) ? f : fz */
    jmp     3f
2:  movaps  %xmm12, %xmm4               /* else: f = 1.0 */
3:
    minsd   %xmm4, %xmm0                /* m = (m < f) ? m : f */
    addq    $56, %r9                    /* next ii (7 doubles = 56 bytes) */
    decl    %r10d
    jnz     1b
    /* -------------------------------------------------------------------- */

    movsd   %xmm0, (%rdx)               /* flat[i] = m */
    addq    $8, %rdx
    addq    $56, %r8                    /* advance base by one cell for next i */
    decq    %r11
    jnz     .Louter
    ret

    /* .size must be evaluated while still in the same section (.text),
       otherwise "." - spark_flattening is not a constant expression. */
    .size   spark_flattening, .-spark_flattening

    .p2align 3
    .section .rodata
.Labs_mask:  .quad   0x7fffffffffffffff /* |x| mask for IEEE double */
.Leps:       .double 1e-99
.Lc85:       .double 0.85
.Ld10:       .double 0.1
.Lone:       .double 1.0
.Lzero:      .double 0.0
.Lc75:       .double 0.75
.Lhalf:      .double 0.5

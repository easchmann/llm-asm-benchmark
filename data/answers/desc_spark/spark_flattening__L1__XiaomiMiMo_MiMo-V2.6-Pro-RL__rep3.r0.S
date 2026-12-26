/* -----------------------------------------------------------------
 *  void spark_flattening(long n, const double *q, double *flat);
 *
 *  System V AMD64 arguments:   rdi = n, rsi = q, rdx = flat
 *
 *  Cell layout inside q (byte offsets from the base of a cell, a cell
 *  being 7 doubles = 56 bytes):
 *      +0  density
 *      +8  x-velocity
 *      +16 y-velocity
 *      +24 z-velocity
 *      +32 pressure
 *      +40 adiabatic index (gamma)
 *      +48 internal energy per unit volume
 *  Base address of cell j :  q + 56*(j+3).
 *
 *  Flattening factor of cell j:
 *      d1   = |p[j+1] - p[j-1]|
 *      d2   = |p[j+2] - p[j-2]|
 *      beta = d1 / max(d2, 1e-99)
 *      z    = d1 / (gamma[j] * p[j])
 *      f    = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
 *      if (u[j+1] < u[j-1]) f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)));
 *      else                       f = 1;
 *
 *  Result:
 *      flat[i] = min( 1, f[i-1], f[i], f[i+1] ) = min(f[i-1], f[i], f[i+1])
 *
 *  f[j] does not depend on i, hence f[j] is evaluated exactly once for
 *  j = -1, 0, ..., n (n+2 evaluations) while the outputs are streamed;
 *  the last three factors live in a 3-deep register pipeline
 *  (xmm1 = f[j-2], xmm2 = f[j-1], xmm3 = f[j]).
 *
 *  Every floating point operation is IEEE-754 binary64 and follows the
 *  order given above, so the result is bit-identical to a direct C
 *  implementation of the description (no NaNs can occur: densities and
 *  pressures are positive, gamma > 1).
 * ----------------------------------------------------------------- */

    .text
    .p2align 4
    .globl  spark_flattening
    .type   spark_flattening, @function

spark_flattening:
    leaq    168(%rsi), %r8        /* r8 = q + 56*3 = base of cell 0        */
    leaq    -56(%r8), %r9         /* r9 = base of cell j, j starts at -1    */
    movl    $3, %r10d             /* countdown until the pipeline is full   */

.Lbody:
    /* ---------- d1 = |p[j+1] - p[j-1]| ---------- */
    movsd   88(%r9), %xmm0        /* p[j+1]                                */
    subsd   -24(%r9), %xmm0       /* p[j+1] - p[j-1]                       */
    andpd   .Labs(%rip), %xmm0    /* d1                                    */

    /* ---------- d2 = |p[j+2] - p[j-2]| ---------- */
    movsd   144(%r9), %xmm4       /* p[j+2]                                */
    subsd   -80(%r9), %xmm4       /* p[j+2] - p[j-2]                       */
    andpd   .Labs(%rip), %xmm4    /* d2                                    */

    /* ---------- beta = d1 / max(d2, 1e-99) ---------- */
    movapd  %xmm4, %xmm5
    maxsd   .L1em99(%rip), %xmm5  /* den = max(d2, 1e-99)                  */
    movapd  %xmm0, %xmm6
    divsd   %xmm5, %xmm6          /* beta = d1 / den                       */

    /* ---------- z = d1 / (gamma[j] * p[j]) ---------- */
    movsd   32(%r9), %xmm7        /* p[j]                                  */
    mulsd   40(%r9), %xmm7        /* gamma[j] * p[j]                       */
    divsd   %xmm7, %xmm0          /* z = d1 / (gamma[j] * p[j])            */

    /* ---------- f = clamp01((0.85 - beta) / (0.85 - 0.75)) ---------- */
    movsd   .L085(%rip), %xmm8
    subsd   %xmm6, %xmm8          /* 0.85 - beta                           */
    divsd   .L085m075(%rip), %xmm8 /* / (0.85 - 0.75), an exact constant    */
    minsd   .Lone(%rip), %xmm8    /* min(., 1)                             */
    maxsd   .Lzero(%rip), %xmm8   /* max(., 0)                             */

    /* ---------- if (u[j+1] < u[j-1]) ... else f = 1 ---------- */
    movsd   64(%r9), %xmm5        /* u[j+1]                                */
    comisd  -48(%r9), %xmm5       /* compare u[j+1] with u[j-1]            */
    jae     .Lflat1               /* u[j+1] >= u[j-1]  ->  f = 1           */
    jp      .Lflat1               /* unordered -> '<' false -> f = 1       */

    movsd   .L075(%rip), %xmm6
    subsd   %xmm0, %xmm6          /* 0.75 - z                              */
    divsd   .Lhalf(%rip), %xmm6   /* / (0.75 - 0.25), exactly the same     */
    minsd   .Lone(%rip), %xmm6    /* min(., 1)                             */
    maxsd   %xmm6, %xmm8          /* f = max(f, min(1, (0.75-z)/0.5))      */
    jmp     .Lfready

.Lflat1:
    movsd   .Lone(%rip), %xmm8    /* f = 1                                 */

.Lfready:
    /* ---------- 3-deep pipeline of the last factors ---------- */
    movapd  %xmm2, %xmm1          /* f[j-2]                                */
    movapd  %xmm3, %xmm2          /* f[j-1]                                */
    movapd  %xmm8, %xmm3          /* f[j]                                  */

    addq    $56, %r9              /* r9 = base of cell j+1                 */
    decl    %r10d
    jg      .Lbody                /* pipeline not filled yet               */

    /* ---------- flat[i] = min(f[j-2], f[j-1], f[j]) ---------- */
    movapd  %xmm1, %xmm7
    minsd   %xmm2, %xmm7
    minsd   %xmm3, %xmm7
    movsd   %xmm7, (%rdx)
    addq    $8, %rdx

    subq    $1, %rdi
    jne     .Lbody
    ret

    .size   spark_flattening, .-spark_flattening

/* ----------------------------------------------------------------- */
    .section .rodata

    .p2align 4
.Labs:                          /* 128-bit positive-float mask (aligned) */
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

.L1em99:
    .double 1e-99               /* lower bound for the denominator       */

.L085:
    .quad   0x3feb333333333333  /* 0.85 (nearest double)                 */
.L075:
    .quad   0x3fe8000000000000  /* 0.75 (exact)                          */
.L085m075:
    .quad   0x3fb9999999999998  /* (0.85 - 0.75) rounded to a double     */
.Lhalf:
    .quad   0x3fe0000000000000  /* 0.5 = (0.75 - 0.25)                   */
.Lone:
    .quad   0x3ff0000000000000  /* 1.0                                   */
.Lzero:
    .quad   0x0000000000000000  /* 0.0                                   */

    .section .note.GNU-stack,"",@progbits

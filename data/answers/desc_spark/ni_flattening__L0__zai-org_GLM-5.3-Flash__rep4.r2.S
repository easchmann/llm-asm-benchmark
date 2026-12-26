/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 *
 * Cell i (0 <= i < n) stores field v at q[7*(i+2) + v] = q[7i + 14 + v]
 * (7 doubles per cell: dens, velx, vely, velz, pres, gamc, rhoe).
 * q has n+4 cells (numbered -2 .. n+1); flat has n outputs.
 *
 * Per-cell byte offsets below are relative to rsi = q + 7*i:
 *   p(i+2): 32    p(i-2):  4        p(i+1): 25    p(i-1): 11
 *   p(i)  : 18    gamc(i): 19       velx(i): 15   velx(i+1): 22
 *
 * Per cell i (reference C):
 *   dp  = |p(i+1) - p(i-1)|
 *   dp2 = |p(i+2) - p(i-2)|
 *   b   = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
 *   z   = dp / (gamc(i) * p(i))
 *   a   = ((0.85 - b) / 0.10) clamped: first <= 1, then >= 0
 *   if (velx(i+1) < velx(i)):  f = max(a, min((0.75 - z)/0.50, 1))
 *   else:                      f = 1.0
 *   flat[i] = min(f, 1.0)
 *
 * The conditional is done branch-free with a cmpltsd mask and a
 * SIMD blend (andpd/andnpd/orpd).  cmpltsd is the exact predicate
 * "DEST < SRC", so the mask is all-ones exactly when
 * Q(i+1,VELX) < Q(i,VELX) (and zero on unordered, matching the C's
 * false-on-NaN `if`).  fz and the candidate value are computed
 * unconditionally; the values are identical to the C's branch.
 */

    .text
    .globl ni_flattening
    .type  ni_flattening,@function

ni_flattening:
    testq %rdi, %rdi                  /* nothing to do for n <= 0 */
    jle   .Ldone

.Lloop:
    /* ---- dp2 = |p(i+2) - p(i-2)| ---------------------------------- */
    movsd  32(%rsi), %xmm1
    subsd   4(%rsi), %xmm1            /* p(i+2) - p(i-2) */
    andpd  .Labsmask(%rip), %xmm1     /* xmm1 = |dp2| */

    /* ---- dp = |p(i+1) - p(i-1)| ----------------------------------- */
    movsd  25(%rsi), %xmm3
    subsd  11(%rsi), %xmm3            /* p(i+1) - p(i-1) */
    andpd  .Labsmask(%rip), %xmm3     /* xmm3 = |dp| */

    /* ---- b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) ---------------------- */
    movsd  .Lc1e99(%rip), %xmm4
    maxsd  %xmm1, %xmm4               /* xmm4 = max(|dp2|, 1e-99) */
    movaps %xmm3, %xmm0
    divsd  %xmm4, %xmm0               /* xmm0 = b */

    /* ---- a = (0.85 - b) / 0.10, clamped to <= 1 then >= 0 ---------- */
    movsd  .Lc085(%rip), %xmm5
    subsd  %xmm0, %xmm5               /* 0.85 - b */
    divsd  .Lc010(%rip), %xmm5        /* / 0.10 */
    minsd  .Lcone(%rip), %xmm5        /* a = min(a, 1.0) */
    maxsd  .Lczero(%rip), %xmm5       /* a = max(a, 0.0) */

    /* ---- z = dp / (gamc(i) * p(i)) --------------------------------- */
    movsd  19(%rsi), %xmm6
    mulsd  18(%rsi), %xmm6
    movaps %xmm3, %xmm2
    divsd  %xmm6, %xmm2               /* xmm2 = z */

    /* ---- mask = (velx(i+1) < velx(i)) ------------------------------- */
    movsd  22(%rsi), %xmm7            /* velx(i+1) */
    movsd  15(%rsi), %xmm0            /* velx(i) */
    cmpltsd %xmm0, %xmm7              /* Intel: CMPLTSD xmm7, xmm0
                                         xmm7 = (velx(i+1) < velx(i))
                                                ? all-ones : 0 */

    /* ---- fz = (0.75 - z) / 0.50, clamped to <= 1 --------------------- */
    movsd  .Lc075(%rip), %xmm0
    subsd  %xmm2, %xmm0               /* 0.75 - z */
    divsd  .Lc050(%rip), %xmm0        /* / 0.50 */
    minsd  .Lcone(%rip), %xmm0        /* fz = min(fz, 1.0) */

    /* ---- cand = max(a, fz) ------------------------------------------ */
    maxsd  %xmm5, %xmm0

    /* ---- f = mask ? cand : 1.0    (blend) ---------------------------- */
    andpd  %xmm7, %xmm0               /* cand & mask */
    movaps %xmm7, %xmm6
    movsd  .Lcone(%rip), %xmm1        /* 1.0 */
    andnpd %xmm1, %xmm6               /* xmm6 = ~mask & 1.0 */
    orpd   %xmm6, %xmm0               /* f = (cand & mask) | (1.0 & ~mask) */

    /* ---- flat[i] = min(f, 1.0) --------------------------------------- */
    minsd  .Lcone(%rip), %xmm0
    movsd  %xmm0, (%rdx)

    addq   $56, %rsi                  /* next cell (7 doubles) */
    addq   $8, %rdx                   /* next output */
    decq   %rdi
    jne    .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff          /* abs-mask for a double */
    .quad 0x0000000000000000
.Lcone:  .double 1.0
.Lc1e99: .double 1e-99
.Lc085:  .double 0.85
.Lc010:  .double 0.10
.Lc075:  .double 0.75
.Lc050:  .double 0.50
.Lczero: .double 0.0

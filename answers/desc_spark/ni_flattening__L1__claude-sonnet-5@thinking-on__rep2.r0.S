/* ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell j (logical index -2 .. n+1) occupies 7 consecutive
 * doubles starting at q[7*(j+2)]:
 *   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 int-energy
 *
 * For logical cell i (0 <= i < n) the needed quantities live at byte
 * offsets relative to base = q + i*56 (56 = 7*8 bytes per cell):
 *   p[i-2] -> base+32     p[i-1] -> base+88     p[i]  -> base+144
 *   p[i+1] -> base+200    p[i+2] -> base+256
 *   u[i]   -> base+120    u[i+1] -> base+176
 *   gamma[i] -> base+152
 */

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8          /* r8 = base pointer, starts at q (= q + 0*56) */
    movq    %rdx, %r9          /* r9 = flat pointer */
    movq    %rdi, %rcx         /* rcx = loop counter */

    /* load constants used throughout the loop into high xmm regs */
    movsd   .Leps(%rip), %xmm9     /* 1e-99 */
    movsd   .Lc085(%rip), %xmm10   /* 0.85 */
    movsd   .Lc010(%rip), %xmm11   /* 0.10 */
    movsd   .Lc075(%rip), %xmm12   /* 0.75 */
    movsd   .Lc050(%rip), %xmm13   /* 0.50 */
    movsd   .Lone(%rip),  %xmm14   /* 1.0 */
    movsd   .Lzero(%rip), %xmm15   /* 0.0 */

.Lloop:
    movsd   32(%r8),  %xmm0    /* pm2 = p[i-2] */
    movsd   88(%r8),  %xmm1    /* pm1 = p[i-1] */
    movsd   144(%r8), %xmm2    /* p0  = p[i]   */
    movsd   200(%r8), %xmm3    /* p1  = p[i+1] */
    movsd   256(%r8), %xmm4    /* p2  = p[i+2] */

    subsd   %xmm1, %xmm3       /* xmm3 = p1 - pm1  (raw d1) */
    subsd   %xmm0, %xmm4       /* xmm4 = p2 - pm2  (raw d2) */

    /* abs(d1) via max(x, -x) */
    movsd   %xmm15, %xmm5
    subsd   %xmm3, %xmm5       /* xmm5 = -raw_d1 */
    maxsd   %xmm5, %xmm3       /* xmm3 = |d1| */

    /* abs(d2) via max(x, -x) */
    movsd   %xmm15, %xmm6
    subsd   %xmm4, %xmm6       /* xmm6 = -raw_d2 */
    maxsd   %xmm6, %xmm4       /* xmm4 = |d2| */

    /* denom_z = gamma[i] * p[i] */
    movsd   152(%r8), %xmm5
    mulsd   %xmm2, %xmm5

    /* b = d1 / max(d2, eps) */
    movsd   %xmm4, %xmm6
    maxsd   %xmm9, %xmm6       /* xmm6 = max(d2, eps) */
    movsd   %xmm3, %xmm7
    divsd   %xmm6, %xmm7       /* xmm7 = b */

    /* z = d1 / denom_z   (reuse xmm0, pm2 no longer needed) */
    movsd   %xmm3, %xmm0
    divsd   %xmm5, %xmm0       /* xmm0 = z */

    /* a = max(0, min(1, (0.85-b)/0.10))  (reuse xmm1, pm1 no longer needed) */
    movsd   %xmm10, %xmm1
    subsd   %xmm7, %xmm1       /* 0.85 - b */
    divsd   %xmm11, %xmm1      /* /0.10 */
    minsd   %xmm14, %xmm1      /* min(1, .) */
    maxsd   %xmm15, %xmm1      /* a = max(0, .) */

    /* load u[i], u[i+1] (reuse xmm2 = p0, xmm3 = d1, no longer needed) */
    movsd   120(%r8), %xmm2    /* u0 */
    movsd   176(%r8), %xmm3    /* u1 */

    /* compare: want jb taken when u1 < u0 */
    ucomisd %xmm2, %xmm3
    jb      .Lcompute_f

    movsd   %xmm14, %xmm4      /* f = 1.0 */
    jmp     .Lafter_f

.Lcompute_f:
    movsd   %xmm12, %xmm4      /* 0.75 (reuse xmm4, d2 no longer needed) */
    subsd   %xmm0, %xmm4       /* 0.75 - z */
    divsd   %xmm13, %xmm4      /* /0.50 */
    minsd   %xmm14, %xmm4      /* min(1, .) */
    maxsd   %xmm1, %xmm4       /* f = max(a, .) */

.Lafter_f:
    minsd   %xmm14, %xmm4      /* flat[i] = min(1, f) */
    movsd   %xmm4, (%r9)

    addq    $56, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret

    .size ni_flattening, . - ni_flattening

    .section .rodata
    .align 8
.Leps:   .double 1e-99
.Lc085:  .double 0.85
.Lc010:  .double 0.10
.Lc075:  .double 0.75
.Lc050:  .double 0.50
.Lone:   .double 1.0
.Lzero:  .double 0.0

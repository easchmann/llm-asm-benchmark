/* spark_flattening: x86-64 SysV, GNU as (AT&T syntax), SSE2 scalar.
 *
 * Register use:
 *   rdi = n, rsi = q, rdx = flat
 *   r9  = pointer to primitive cell i (q + 168 + 56*i); all neighbour
 *         accesses are constant displacements from r9
 *   rcx = i
 *   xmm6 = m, xmm8 = 0.85, xmm9 = 0.75, xmm10 = 0.85-0.75,
 *   xmm11 = 0.75-0.25, xmm12 = 1.0, xmm13 = 0.0, xmm14 = 1e-99,
 *   xmm15 = |.| mask
 *
 * Cell k relative to i lives at r9 + 56*k; field offsets are
 *   u = +8, p = +32, gamma = +40.
 * For j = i+t (t = -1, 0, 1) the accesses are at relative cells
 * t-3 .. t+3, which lie in [-3, n+2] for 0 <= i <= n-1.
 */

    .section .rodata
    .balign 8
.Lc85:   .double 0.85
.Lc75:   .double 0.75
.Lc25:   .double 0.25
.Lone:   .double 1.0
.Ltiny:  .double 1e-99

    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    testq %rdi, %rdi
    jle .Ldone

    leaq 168(%rsi), %r9            /* cell 0 = q + 7*3*8 */
    xorl %ecx, %ecx

    movsd .Lc85(%rip), %xmm8
    movsd .Lc75(%rip), %xmm9
    movsd .Lc25(%rip), %xmm7
    movapd %xmm8, %xmm10
    subsd %xmm9, %xmm10            /* w1 = 0.85 - 0.75 */
    movapd %xmm9, %xmm11
    subsd %xmm7, %xmm11            /* w2 = 0.75 - 0.25 */
    movsd .Lone(%rip), %xmm12
    xorpd %xmm13, %xmm13
    movsd .Ltiny(%rip), %xmm14
    movabsq $0x7fffffffffffffff, %rax
    movq %rax, %xmm15

.Louter:
    movapd %xmm12, %xmm6           /* m = 1 */

    /* ---- j = i-1  (t = -1) ---- */
    movsd 8(%r9), %xmm2            /* u[j+1] = U(0) */
    ucomisd -104(%r9), %xmm2       /* compare with u[j-1] = U(-2) */
    jae .Lskip_m1                  /* not (u[j+1] < u[j-1]) -> f = 1 */
    movsd 32(%r9), %xmm0           /* p[j+1] = P(0) */
    subsd -80(%r9), %xmm0          /* - p[j-1] = P(-2) */
    andpd %xmm15, %xmm0            /* d1 */
    movsd 88(%r9), %xmm1           /* p[j+2] = P(1) */
    subsd -136(%r9), %xmm1         /* - p[j-2] = P(-3) */
    andpd %xmm15, %xmm1            /* d2 */
    maxsd %xmm14, %xmm1            /* max(d2, 1e-99) */
    movapd %xmm0, %xmm4
    divsd %xmm1, %xmm4             /* beta = d1 / max(d2,1e-99) */
    movapd %xmm8, %xmm5
    subsd %xmm4, %xmm5             /* 0.85 - beta */
    divsd %xmm10, %xmm5
    minsd %xmm12, %xmm5
    maxsd %xmm13, %xmm5            /* fb = clamp01((0.85-beta)/w1) */
    movsd -16(%r9), %xmm2          /* gamma[j] = G(-1) */
    mulsd -24(%r9), %xmm2          /* * p[j] = P(-1) */
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3             /* z = d1 / (gamma*p) */
    movapd %xmm9, %xmm4
    subsd %xmm3, %xmm4             /* 0.75 - z */
    divsd %xmm11, %xmm4
    minsd %xmm12, %xmm4            /* min(1, (0.75-z)/0.5) */
    maxsd %xmm4, %xmm5             /* f = max(fb, fz) */
    minsd %xmm5, %xmm6             /* m = min(m, f) */
.Lskip_m1:

    /* ---- j = i  (t = 0) ---- */
    movsd 64(%r9), %xmm2           /* u[j+1] = U(1) */
    ucomisd -48(%r9), %xmm2        /* vs u[j-1] = U(-1) */
    jae .Lskip_0
    movsd 88(%r9), %xmm0           /* p[j+1] = P(1) */
    subsd -24(%r9), %xmm0          /* - p[j-1] = P(-1) */
    andpd %xmm15, %xmm0            /* d1 */
    movsd 144(%r9), %xmm1          /* p[j+2] = P(2) */
    subsd -80(%r9), %xmm1          /* - p[j-2] = P(-2) */
    andpd %xmm15, %xmm1            /* d2 */
    maxsd %xmm14, %xmm1
    movapd %xmm0, %xmm4
    divsd %xmm1, %xmm4             /* beta */
    movapd %xmm8, %xmm5
    subsd %xmm4, %xmm5
    divsd %xmm10, %xmm5
    minsd %xmm12, %xmm5
    maxsd %xmm13, %xmm5            /* fb */
    movsd 40(%r9), %xmm2           /* gamma[j] = G(0) */
    mulsd 32(%r9), %xmm2           /* * p[j] = P(0) */
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3             /* z */
    movapd %xmm9, %xmm4
    subsd %xmm3, %xmm4
    divsd %xmm11, %xmm4
    minsd %xmm12, %xmm4            /* fz */
    maxsd %xmm4, %xmm5
    minsd %xmm5, %xmm6
.Lskip_0:

    /* ---- j = i+1  (t = 1) ---- */
    movsd 120(%r9), %xmm2          /* u[j+1] = U(2) */
    ucomisd 8(%r9), %xmm2          /* vs u[j-1] = U(0) */
    jae .Lskip_p1
    movsd 144(%r9), %xmm0          /* p[j+1] = P(2) */
    subsd 32(%r9), %xmm0           /* - p[j-1] = P(0) */
    andpd %xmm15, %xmm0            /* d1 */
    movsd 200(%r9), %xmm1          /* p[j+2] = P(3) */
    subsd -24(%r9), %xmm1          /* - p[j-2] = P(-1) */
    andpd %xmm15, %xmm1            /* d2 */
    maxsd %xmm14, %xmm1
    movapd %xmm0, %xmm4
    divsd %xmm1, %xmm4             /* beta */
    movapd %xmm8, %xmm5
    subsd %xmm4, %xmm5
    divsd %xmm10, %xmm5
    minsd %xmm12, %xmm5
    maxsd %xmm13, %xmm5            /* fb */
    movsd 96(%r9), %xmm2           /* gamma[j] = G(1) */
    mulsd 88(%r9), %xmm2           /* * p[j] = P(1) */
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3             /* z */
    movapd %xmm9, %xmm4
    subsd %xmm3, %xmm4
    divsd %xmm11, %xmm4
    minsd %xmm12, %xmm4            /* fz */
    maxsd %xmm4, %xmm5
    minsd %xmm5, %xmm6
.Lskip_p1:

    movsd %xmm6, (%rdx,%rcx,8)     /* flat[i] = m */
    addq $56, %r9
    incq %rcx
    cmpq %rdi, %rcx
    jb .Louter

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits

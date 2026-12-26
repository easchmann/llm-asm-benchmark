/*
 * spark_flattening(long n, const double *q, double *flat)
 *
 * Computes the flattening coefficient for each of the n interior cells.
 *
 * Cell v (v = -3 .. n+2) state is at q[7*(v+3) + c], c = 0..6:
 *   0: density, 1: u (x-vel), 2: v, 3: w, 4: p, 5: gamma, 6: e
 *
 * For each cell j (j = i-1, i, i+1):
 *   dp_j  = |p_{j+1} - p_{j-1}|
 *   b_j   = dp_j / max(1e-99, |p_{j+2} - p_{j-2}|)
 *   Z_j   = dp_j / (gamma_j * p_j)
 *   a_j   = max(0, min(1, (0.85 - b_j)/(0.85 - 0.75)))
 *   f_j   = max(a_j, min(1, (0.75 - Z_j)/(0.75 - 0.25)))  if u_{j+1} < u_{j-1}
 *   f_j   = 1                                             otherwise
 *   flat_i = min(f_{i-1}, f_i, f_{i+1})
 *
 * Implementation: a sliding window keeps f_{i-1}, f_i, f_{i+1} in
 * xmm4/xmm5/xmm6; each f_j is computed exactly once by the local
 * helper .Lfcompute (entered with rcx = &p_j, result in xmm0).
 * Total j range needed is -1 .. n, all inside the guard-cell region.
 *
 * Register usage:
 *   xmm4/xmm5/xmm6 : f_{i-1}, f_i, f_{i+1}   (survive helper calls)
 *   xmm9  : eta (1e-99)
 *   xmm10 : 0.0
 *   xmm11 : unused
 *   xmm12 : 0.85 - 0.75  (folded exactly at runtime)
 *   xmm13 : 0.85
 *   xmm14 : 1.0
 *   xmm15 : absolute-value mask
 *
 * Only SSE2 scalar instructions are used. No external calls. No AVX-512.
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

spark_flattening:
    /* Load constants held permanently in registers */
    movapd  .Labs(%rip),  %xmm15        /* |x| mask (16B aligned) */
    movsd   .Lone(%rip),  %xmm14        /* 1.0 */
    movsd   .Lzero(%rip), %xmm10        /* 0.0 */
    movsd   .Lc085(%rip), %xmm13        /* 0.85 */
    movapd  %xmm13, %xmm12
    subsd   .Lc075(%rip), %xmm12        /* (0.85 - 0.75), exact */
    subsd   .Lc075(%rip), %xmm11        /* placeholder: xmm11 = 0.85-0.75 (unused) */
    movsd   .Lc075(%rip), %xmm11        /* 0.75 */
    movsd   .Leta(%rip),  %xmm9         /* 1e-99 */

    /* f_{-1}: j = -1  ->  q + 56*2 + 32 */
    lea     144(%rsi), %rcx
    call    .Lfcompute
    movapd  %xmm0, %xmm4

    /* f_0: j = 0  ->  q + 56*3 + 32 */
    lea     200(%rsi), %rcx
    call    .Lfcompute
    movapd  %xmm0, %xmm5

    test    %rdi, %rdi
    jz      .Ldone

.Lloop:
    add     $56, %rcx                   /* advance to p_{i+1} */
    call    .Lfcompute
    movapd  %xmm0, %xmm6                /* f_{i+1} */

    /* flat[i] = min(f_{i-1}, f_i, f_{i+1}) */
    movapd  %xmm4, %xmm0
    minsd   %xmm5, %xmm0
    minsd   %xmm6, %xmm0
    movsd   %xmm0, (%rdx)
    add     $8, %rdx

    /* shift window */
    movapd  %xmm5, %xmm4
    movapd  %xmm6, %xmm5

    dec     %rdi
    jnz     .Lloop
.Ldone:
    ret

/*
 * .Lfcompute: flattening factor f_j for one cell.
 *   in : %rcx -> &p_j   (q + 56*(j+3) + 32)
 *   out: %xmm0 = f_j
 *   clobbers: xmm0..xmm3 only (xmm4..xmm15 preserved, rcx preserved)
 *
 * offsets from %rcx:
 *   p_j = 0, gamma_j = +8, p_{j-1} = -56, p_{j+1} = +56,
 *   p_{j-2} = -112, p_{j+2} = +112, u_{j-1} = -80, u_{j+1} = +32
 */
.Lfcompute:
    movsd   56(%rcx), %xmm0             /* p_{j+1} */
    subsd   -56(%rcx), %xmm0            /* p_{j+1} - p_{j-1} */
    andpd   %xmm15, %xmm0               /* dp_j = |...| */
    movapd  %xmm0, %xmm3                /* save dp_j for Z_j */

    movsd   112(%rcx), %xmm1            /* p_{j+2} */
    subsd   -112(%rcx), %xmm1
    andpd   %xmm15, %xmm1               /* |p_{j+2} - p_{j-2}| */
    maxsd   %xmm9, %xmm1                /* max(eta, |...|) */
    divsd   %xmm1, %xmm0                /* b_j = dp_j / max(eta, ...) */
    movapd  %xmm0, %xmm2                /* b_j */

    movapd  %xmm13, %xmm0               /* 0.85 */
    subsd   %xmm2, %xmm0                /* 0.85 - b_j */
    divsd   %xmm12, %xmm0               /* / (0.85 - 0.75) */
    minsd   %xmm14, %xmm0               /* min(1, ...) */
    maxsd   %xmm10, %xmm0               /* a_j = max(0, ...) */

    /* Z_j = dp_j / (gamma_j * p_j) */
    movsd   8(%rcx), %xmm1              /* gamma_j */
    mulsd   (%rcx), %xmm1               /* gamma_j * p_j */
    divsd   %xmm1, %xmm3                /* Z_j */

    /* second clamp term: (0.75 - Z_j)/(0.75 - 0.25) = 2*(0.75 - Z_j) */
    movapd  %xmm11, %xmm1               /* 0.75 */
    subsd   %xmm3, %xmm1                /* 0.75 - Z_j */
    addsd   %xmm1, %xmm1                /* / 0.5 (exact) */
    minsd   %xmm14, %xmm1               /* min(1, ...) */

    /* direction test: f = max(a, clamp2) only if u_{j+1} < u_{j-1} */
    movsd   32(%rcx), %xmm2             /* u_{j+1} */
    comisd  -80(%rcx), %xmm2            /* compare with u_{j-1} */
    jp      1f                          /* unordered -> f = 1 */
    jae     1f                          /* u_{j+1} >= u_{j-1} -> f = 1 */
    maxsd   %xmm1, %xmm0                /* f_j = max(a_j, min(1, ...)) */
    ret
1:  movapd  %xmm14, %xmm0               /* f_j = 1 */
    ret

    .section .rodata
    .align 16
.Labs:                                  /* abs mask (low 16B) */
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Leta:
    .double 1e-99

/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V ABI.
 * Scalar SSE2 only.  No calls, no AVX-512.
 *
 * rdi = n, rsi = q, rdx = flat
 *
 * %rsi is a walking pointer such that at the iteration for cell i it
 * points at q[7*(i+2)], i.e. the base of the 7-double block of the
 * memory cell whose "state index" is i+2.  With that anchor, cell i+k,
 * value v sits at byte offset 8*(7*k + v) from %rsi:
 *
 *   density  v=0,  ux v=1,  uy v=2,  uz v=3,  p v=4,  gamma v=5,  e v=6
 *
 * hence for cell i (k=0)   : p_i at +32,  gamma_i at +40,  u_i at +8
 *        cell i+1 (k=+1)   : p_{i+1} at 56+32 = +88, u_{i+1} at 56+8 = +64
 *        cell i-1 (k=-1)   : p_{i-1} at -56+32 = -24
 *        cell i+2 (k=+2)   : p_{i+2} at 112+32 = +144
 *        cell i-2 (k=-2)   : p_{i-2} at -112+32 = -80
 *
 * (The previous version forgot the initial +14-double shift of %rsi:
 *  %rsi must start at q + 7*2*8 = q + 112, not at q.)
 */
        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

ni_flattening:
        lea     112(%rsi), %rsi         /* anchor for cell i = 0 */
        mov     %rdi, %rcx              /* loop counter = n (n >= 1) */
.Lloop:
        /* d = |p[i+1] - p[i-1]| */
        movsd   88(%rsi), %xmm4         /* p_{i+1} */
        subsd   -24(%rsi), %xmm4        /* p_{i-1} */
        andpd   .Labs(%rip), %xmm4
        /* denom = max(|p[i+2] - p[i-2]|, 1e-99) */
        movsd   144(%rsi), %xmm1        /* p_{i+2} */
        subsd   -80(%rsi), %xmm1        /* p_{i-2} */
        andpd   .Labs(%rip), %xmm1
        maxsd   .Le99(%rip), %xmm1
        /* b = d / denom */
        movapd  %xmm4, %xmm0
        divsd   %xmm1, %xmm0
        /* g0 = (0.85 - b) / 0.10 clamped to [0, 1] */
        movsd   .Lp85(%rip), %xmm2
        subsd   %xmm0, %xmm2
        divsd   .Lpt10(%rip), %xmm2
        minsd   .Lone(%rip), %xmm2
        maxsd   .Lzero(%rip), %xmm2
        /* z = d / (gamma_i * p_i) */
        movapd  %xmm4, %xmm3
        movsd   32(%rsi), %xmm5         /* p_i */
        mulsd   40(%rsi), %xmm5         /* gamma_i */
        divsd   %xmm5, %xmm3
        /* g1 = min((0.75 - z) / 0.50, 1)  (may go negative) */
        movsd   .Lp75(%rip), %xmm5
        subsd   %xmm3, %xmm5
        divsd   .Lpt50(%rip), %xmm5
        minsd   .Lone(%rip), %xmm5
        /* result = max(g0, g1), finally capped at 1 */
        maxsd   %xmm5, %xmm2
        minsd   .Lone(%rip), %xmm2

        /* condition: u_{i+1} < u_i  ->  use coefficient, else 1 */
        movsd   64(%rsi), %xmm6         /* u_{i+1} */
        comisd  8(%rsi), %xmm6          /* compare with u_i */
        jae     .Lflat_one              /* u_{i+1} >= u_i  ->  flat = 1 */
        movsd   %xmm2, (%rdx)
        jmp     .Lnext
.Lflat_one:
        movsd   .Lone(%rip), %xmm2
        movsd   %xmm2, (%rdx)
.Lnext:
        add     $56, %rsi               /* advance one cell (7 doubles) */
        add     $8, %rdx
        dec     %rcx
        jnz     .Lloop
        ret

        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  16
.Labs:                          /* absolute-value mask for andpd */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Le99:                          /* epsilon floor for denominator */
        .double 1e-99
.Lp85:
        .double 0.85
.Lpt10:
        .double 0.10
.Lp75:
        .double 0.75
.Lpt50:
        .double 0.50
.Lone:
        .double 1.0
.Lzero:
        .double 0.0

        .section .note.GNU-stack,"",@progbits

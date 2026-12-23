/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses scalar SSE2 only. No calls, no AVX-512.
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

/*
 * rdi = n, rsi = q, rdx = flat
 * Walking pointer rsi always points at cell i (q + 7*i).
 * Cell-relative offsets (bytes):
 *   density      v=0 :  +0
 *   velocity x   v=1 :  +8
 *   velocity y   v=2 : +16
 *   velocity z   v=3 : +24
 *   pressure     v=4 : +32
 *   gamma        v=5 : +40
 *   e            v=6 : +48
 */
ni_flattening:
        mov     rcx, rdi                /* loop counter = n (n >= 1) */
.Lloop:
        /* d = |p[i+1] - p[i-1]| */
        movsd   xmm4, [rsi+88]          /* p_{i+1} */
        subsd   xmm4, [rsi-24]          /* p_{i-1} */
        andpd   xmm4, .Labs(%rip)
        /* denominator = max(|p[i+2] - p[i-2]|, 1e-99) */
        movsd   xmm1, [rsi+144]         /* p_{i+2} */
        subsd   xmm1, [rsi-80]          /* p_{i-2} */
        andpd   xmm1, .Labs(%rip)
        maxsd   xmm1, .Le99(%rip)
        /* b = d / denominator */
        movapd  xmm0, xmm4
        divsd   xmm0, xmm1
        /* f0 = clamp((0.85 - b) / 0.10, 0, 1) */
        movsd   xmm2, .Lp85(%rip)
        subsd   xmm2, xmm0
        divsd   xmm2, .Lpt10(%rip)
        minsd   xmm2, .Lone(%rip)
        maxsd   xmm2, .Lzero(%rip)
        /* z = d / (gamma_i * p_i) */
        movapd  xmm3, xmm4
        movsd   xmm5, [rsi+32]          /* p_i */
        mulsd   xmm5, [rsi+40]          /* gamma_i */
        divsd   xmm3, xmm5
        /* f1 = min((0.75 - z) / 0.50, 1)  (may go negative) */
        movsd   xmm5, .Lp75(%rip)
        subsd   xmm5, xmm3
        divsd   xmm5, .Lpt50(%rip)
        minsd   xmm5, .Lone(%rip)
        /* result = max(f0, f1), finally capped at 1 */
        maxsd   xmm2, xmm5
        minsd   xmm2, .Lone(%rip)

        /* condition: u_{i+1} < u_i  ->  use coefficient, else 1 */
        movsd   xmm6, [rsi+64]          /* u_{i+1} */
        comisd  xmm6, [rsi+8]           /* u_i     */
        jae     .Lflat_one
        movsd   [rdx], xmm2
        jmp     .Lnext
.Lflat_one:
        movsd   xmm2, .Lone(%rip)
        movsd   [rdx], xmm2
.Lnext:
        add     rsi, 56                 /* advance one cell (7 doubles) */
        add     rdx, 8
        dec     rcx
        jnz     .Lloop
        ret

        .size   ni_flattening, .-ni_flattening

        .section .rodata.cst16,"aM",@progbits,16
        .align  16
.Labs:                          /* absolute-value mask for andpd */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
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

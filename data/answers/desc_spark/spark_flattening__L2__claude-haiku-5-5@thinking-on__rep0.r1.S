/*
 * void spark_flattening(long n, const double *q, double *flat)
 * System V AMD64 ABI: rdi = n, rsi = q, rdx = flat
 *
 * Computes f_j for j = -1 .. n in one pass and keeps a rolling window
 * (f_{j-2}, f_{j-1}) in xmm9 and xmm8, so no scratch memory is needed.
 * flat[i] = min(f_{i-1}, f_i, f_{i+1}) is stored when j = i+1 >= 1.
 * Only caller-saved registers are used, and no other function is called.
 *
 * Cell layout: cell i starts at q + 56*(i+3) bytes.
 * Offsets inside a cell: density 0, u 8, v 16, w 24, p 32, gamma 40, e 48.
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

spark_flattening:
        /* xmm15 = 0.85 - 0.75, computed exactly as in the C expression */
        movsd   c_085(%rip), %xmm15
        subsd   c_075(%rip), %xmm15

        /* rolling window: xmm8 = f_{j-1}, xmm9 = f_{j-2}, both start at 1 */
        movsd   c_1(%rip), %xmm8
        movsd   c_1(%rip), %xmm9

        movq    $-1, %r11               /* j = -1 */

.Lloop:
        /* rax = address of cell j = q + 56*(j+3) */
        lea     3(%r11), %r8
        imul    $56, %r8, %r8
        lea     (%rsi,%r8), %rax

        /* dp = |p_{j+1} - p_{j-1}| */
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   absmask(%rip), %xmm0

        /* dp2 = max(eta, |p_{j+2} - p_{j-2}|) */
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   absmask(%rip), %xmm1
        maxsd   c_eta(%rip), %xmm1

        /* b = dp / dp2 */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2

        /* Z = dp / (gamma_j * p_j) */
        movsd   40(%rax), %xmm3
        mulsd   32(%rax), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4

        /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
        movsd   c_085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   %xmm15, %xmm5
        minsd   c_1(%rip), %xmm5
        maxsd   c_0(%rip), %xmm5

        /* g = min(1, (0.75 - Z) / (0.75 - 0.25)); f = max(g, a) */
        movsd   c_075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   c_05(%rip), %xmm6
        minsd   c_1(%rip), %xmm6
        maxsd   %xmm5, %xmm6            /* xmm6 = f_j candidate */

        /*
         * Keep f_j if u_{j+1} < u_{j-1}, otherwise f_j = 1.
         * ucomisd sets CF/ZF; ja is taken only when u_{j-1} > u_{j+1}
         * (false for NaN, which gives f_j = 1 as in the C expression).
         */
        movsd   -48(%rax), %xmm7        /* u_{j-1} */
        ucomisd 64(%rax), %xmm7         /* compare u_{j-1} with u_{j+1} */
        ja      .Lkeep
        movsd   c_1(%rip), %xmm6
.Lkeep:
        /* xmm6 = f_j. Output flat[j-1] = min(f_{j-2}, f_{j-1}, f_j) when j >= 1 */
        movapd  %xmm9, %xmm10
        minsd   %xmm8, %xmm10
        minsd   %xmm6, %xmm10

        cmpq    $1, %r11
        jl      .Lskip
        movsd   %xmm10, -8(%rdx,%r11,8) /* flat[j-1] */
.Lskip:
        /* shift the window */
        movapd  %xmm8, %xmm9
        movapd  %xmm6, %xmm8

        incq    %r11
        cmpq    %rdi, %r11
        jle     .Lloop                  /* continue while j <= n */

        ret

        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .balign 16
absmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .balign 8
c_eta:  .double 1e-99
c_085:  .double 0.85
c_075:  .double 0.75
c_05:   .double 0.5
c_1:    .double 1.0
c_0:    .double 0.0

        .section .note.GNU-stack,"",@progbits

/*
 * spark_flattening(long n, const double *q, double *flat)
 *
 * SysV x86-64:  rdi = n, rsi = q, rdx = flat
 *
 * q holds 7 doubles per cell for the n+6 cells -3 .. n+2, laid out
 *     [density, u_x, u_y, u_z, pressure, gamma, internal energy]
 * value v of cell i is at q[7*(i+3)+v].
 *
 * With P(i) = q[7*(i+3)+4], G(i) = q[7*(i+3)+5], U(i) = q[7*(i+3)+1]
 * (byte offsets from rp = &P(j):  P(j-2) rp-112, P(j-1) rp-56, P(j) rp,
 *  P(j+1) rp+56, P(j+2) rp+112, U(j-1) rp-80, U(j+1) rp+32, G(j) rp+8):
 *
 *   d      = |P(j+1) - P(j-1)|
 *   beta   = d / max(|P(j+2) - P(j-2)|, 1e-99)
 *   z      = d / (G(j) * P(j))
 *   A      = clamp01( (0.85 - beta) / (0.85 - 0.75) )
 *   B      = min( 1, (0.75 - z) / (0.75 - 0.25) )
 *   V(j)   = (U(j+1) < U(j-1)) ? max(A,B) : 1
 *   flat[i]= min(V(i-1), V(i), V(i+1))
 *
 * The V(j) are computed once for j = -1 .. n in a streaming fashion
 * (rolling window of three computed values), so each cell value is
 * evaluated exactly once and no extra storage is needed.
 */

        .text
        .p2align 4
        .globl spark_flattening
        .type spark_flattening, @function
spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* constants */
        movsd   .LC_one(%rip), %xmm8          /* 1.0                      */
        movsd   .LC_085(%rip), %xmm9          /* 0.85                     */
        movsd   .LC_k1(%rip),  %xmm10         /* 0.85 - 0.75              */
        movsd   .LC_075(%rip), %xmm11         /* 0.75                     */
        movapd  %xmm8, %xmm12                 /* V(j-2), rolling          */
        movapd  %xmm8, %xmm13                 /* V(j-1), rolling          */
        movupd  .LC_abs(%rip), %xmm14         /* sign bit mask (fabs)     */
        xorpd   %xmm15, %xmm15                /* 0.0                      */

        leaq    144(%rsi), %r11               /* rp = &P(j), j = -1       */
        leaq    -24(%rdx), %r8                /* &flat[j-1] before flat[0]*/
        leaq    2(%rdi), %rcx                 /* j = -1 .. n  (n+2 runs)  */

        .p2align 4
.Lloop:
        addq    $8, %r8                       /* r8 = &flat[j-1]          */

        /* d = |P(j+1) - P(j-1)|  (computed first, reused for z)         */
        movsd   56(%r11), %xmm0
        subsd   -56(%r11), %xmm0
        andpd   %xmm14, %xmm0                 /* xmm0 = d                 */

        /* den = max(|P(j+2) - P(j-2)|, 1e-99) ; beta = d / den           */
        movsd   112(%r11), %xmm1
        subsd   -112(%r11), %xmm1
        andpd   %xmm14, %xmm1
        maxsd   .LC_1em99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                  /* xmm2 = beta              */

        /* z = d / (gamma(j) * P(j))                                     */
        movsd   (%r11), %xmm3                 /* P(j)                     */
        mulsd   8(%r11), %xmm3                /* * gamma(j)               */
        divsd   %xmm3, %xmm0                  /* xmm0 = z                 */

        /* A = clamp01( (0.85 - beta) / (0.85 - 0.75) )                   */
        movapd  %xmm9, %xmm4
        subsd   %xmm2, %xmm4
        divsd   %xmm10, %xmm4
        maxsd   %xmm15, %xmm4                 /* clamp lower to 0         */
        minsd   %xmm8, %xmm4                  /* clamp upper to 1         */

        /* B = min(1, (0.75 - z) / (0.75 - 0.25))  ; 0.75-0.25 = 0.5      */
        movapd  %xmm11, %xmm5
        subsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm5                  /* exact *2 == /0.5         */
        minsd   %xmm8, %xmm5                  /* cap at 1                 */

        maxsd   %xmm5, %xmm4                  /* xmm4 = max(A, B)         */

        /* value = (U(j+1) < U(j-1)) ? max(A,B) : 1                       */
        movsd   32(%r11), %xmm6               /* U(j+1)                   */
        movsd   -80(%r11), %xmm7              /* U(j-1)                   */
        ucomisd %xmm6, %xmm7                  /* U(j-1) ? U(j+1)          */
        ja      .Lkeep                        /* strictly below -> keep   */
        movapd  %xmm8, %xmm4                  /* otherwise value = 1.0    */
.Lkeep:

        /* flat[j-1] = min(V(j-2), V(j-1), V(j))                          */
        movapd  %xmm4, %xmm0                  /* V(j)                     */
        minsd   %xmm13, %xmm0                 /* V(j-1)                   */
        minsd   %xmm12, %xmm0                 /* V(j-2)                   */

        cmpq    %rdx, %r8                     /* j >= 1 ?                 */
        jl      .Lnostore
        movsd   %xmm0, (%r8)
.Lnostore:

        movapd  %xmm13, %xmm12                /* roll the window          */
        movapd  %xmm4, %xmm13

        addq    $56, %r11                     /* next cell                */
        decq    %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size spark_flattening, .-spark_flattening

        .section .rodata
        .align 16
.LC_abs:
        .quad   0x7FFFFFFFFFFFFFFF            /* double sign clear mask   */
        .quad   0
        .align 8
.LC_one:
        .quad   0x3FF0000000000000            /* 1.0                      */
.LC_085:
        .quad   0x3FFA666666666666            /* 0.85                     */
.LC_k1:
        .quad   0x3FB9999999999998            /* 0.85 - 0.75 (exact diff) */
.LC_075:
        .quad   0x3FE8000000000000            /* 0.75                     */
.LC_1em99:
        .double 1e-99

        .section .note.GNU-stack,"",@progbits

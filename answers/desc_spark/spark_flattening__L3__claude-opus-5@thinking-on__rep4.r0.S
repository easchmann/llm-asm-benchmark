/* spark_flattening: SPARK/PPM-style flattening coefficient
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2
 *   value v of cell i at q[7*(i+3)+v]
 *   v = 0 rho, 1 ux, 2 uy, 3 uz, 4 p, 5 gamma, 6 eint
 *
 * for each cell i:
 *   for j in {i-1, i, i+1}:
 *     d    = |p[j+1] - p[j-1]|
 *     den  = max(|p[j+2] - p[j-2]|, 1e-99)
 *     beta = d / den
 *     z    = d / (gamma[j] * p[j])
 *     if (ux[j+1] < ux[j-1])
 *        a = clamp((0.85 - beta)/(0.85-0.75), 0, 1)
 *        b = min((0.75 - z)/(0.75-0.25), 1)
 *        v_j = max(a, b)
 *     else
 *        v_j = 1
 *   flat[i] = min(v_{i-1}, v_i, v_{i+1})
 */

        .section .rodata
        .align 16
.Labs:  .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
.Ltiny: .double 1e-99
        .double 0.0
.Lone:  .double 1.0
        .double 0.0
.Lc85:  .double 0.85
        .double 0.0
.Lc75:  .double 0.75
        .double 0.0
/* exact value of the double 0.85 minus the double 0.75 (the subtraction is
 * exact, so this is bit-identical to evaluating 0.85-0.75 at run time) */
.Ld1:   .quad   0x3FB9999999999998
        .quad   0x0000000000000000

        .text

/* Compute the per-j flattening value for the cell whose *pressure* address
 * is in \ptr  (i.e. \ptr = q + 56*(j+3) + 32).  Result in low half of xmm0.
 * Clobbers xmm0..xmm7.
 *
 * offsets relative to \ptr:
 *   p[j]      :    0      gamma[j] :   +8
 *   p[j+1]    :  +56      p[j-1]   :  -56
 *   p[j+2]    : +112      p[j-2]   : -112
 *   ux[j+1]   :  +32      ux[j-1]  :  -80
 */
.macro  VAL ptr
        /* d = |p[j+1] - p[j-1]| */
        vmovsd    56(\ptr), %xmm0
        vsubsd    -56(\ptr), %xmm0, %xmm0
        vandpd    .Labs(%rip), %xmm0, %xmm0
        /* den = max(|p[j+2] - p[j-2]|, 1e-99) */
        vmovsd    112(\ptr), %xmm1
        vsubsd    -112(\ptr), %xmm1, %xmm1
        vandpd    .Labs(%rip), %xmm1, %xmm1
        vmaxsd    .Ltiny(%rip), %xmm1, %xmm1
        /* beta = d / den */
        vdivsd    %xmm1, %xmm0, %xmm1
        /* z = d / (gamma[j] * p[j]) */
        vmovsd    8(\ptr), %xmm2
        vmulsd    (\ptr), %xmm2, %xmm2
        vdivsd    %xmm2, %xmm0, %xmm2
        /* a = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1) */
        vmovsd    .Lc85(%rip), %xmm3
        vsubsd    %xmm1, %xmm3, %xmm3
        vdivsd    .Ld1(%rip), %xmm3, %xmm3
        vxorpd    %xmm4, %xmm4, %xmm4
        vmaxsd    %xmm4, %xmm3, %xmm3
        vminsd    .Lone(%rip), %xmm3, %xmm3
        /* b = min((0.75 - z) / 0.5, 1) ; /0.5 is exact as *2 */
        vmovsd    .Lc75(%rip), %xmm5
        vsubsd    %xmm2, %xmm5, %xmm5
        vaddsd    %xmm5, %xmm5, %xmm5
        vminsd    .Lone(%rip), %xmm5, %xmm5
        /* val = max(a, b) */
        vmaxsd    %xmm5, %xmm3, %xmm3
        /* select: (ux[j+1] < ux[j-1]) ? val : 1.0 */
        vmovsd    .Lone(%rip), %xmm6
        vmovsd    32(\ptr), %xmm7
        vcmpltsd  -80(\ptr), %xmm7, %xmm7
        vblendvpd %xmm7, %xmm3, %xmm6, %xmm0
.endm

        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* rcx = pressure address of cell j, start with j = -1:
         *   q + 56*(-1+3) + 32 = q + 144 */
        leaq    144(%rsi), %rcx

        VAL     %rcx                    /* val(-1) */
        vmovapd %xmm0, %xmm8            /* prev2 */

        addq    $56, %rcx               /* j = 0 */
        VAL     %rcx                    /* val(0)  */
        vmovapd %xmm0, %xmm9            /* prev1 */

        xorl    %eax, %eax              /* i = 0 */

.Lloop:
        addq    $56, %rcx               /* j = i+1 */
        VAL     %rcx                    /* val(i+1) in xmm0 */

        vminsd  %xmm8, %xmm0, %xmm1
        vminsd  %xmm9, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)

        vmovapd %xmm9, %xmm8            /* shift window */
        vmovapd %xmm0, %xmm9

        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening
        .section .note.GNU-stack,"",@progbits

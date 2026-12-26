/* call-id: 880811 */
/* void spark_flattening(long n, const double *q, double *flat)
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2, cell i at q + 56*(i+3).
 *   offset 0  : density
 *   offset 8  : x-velocity
 *   offset 32 : pressure
 *   offset 40 : gamma
 *
 * flat[i] = min(f_{i-1}, f_i, f_{i+1}),  i = 0 .. n-1
 *
 * f_j:
 *   dp    = |p_{j+1} - p_{j-1}|
 *   den   = max(1e-99, |p_{j+2} - p_{j-2}|)
 *   b     = dp/den
 *   Z     = dp/(gamma_j * p_j)
 *   a     = max(0, min(1, (0.85 - b)/0.10))
 *   f     = (u_{j+1} < u_{j-1}) ? max(a, min(1, (0.75 - Z)/0.50)) : 1
 *
 * f_j is needed for j = -1 .. n, which touches p_{-3} .. p_{n+2}
 * and u_{-2} .. u_{n+1}: all inside the guarded region.
 */

        .section .rodata
        .align 16
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
        .align 8
.LCeta:     .double 1e-99
.LCone:     .double 1.0
.LC085:     .double 0.85
.LC075:     .double 0.75
.LCi01:     .double 10.0        /* 1/(0.85-0.75) */
.LCi05:     .double 2.0         /* 1/(0.75-0.25) */

        .text

/* ------------------------------------------------------------------ *
 * FBODY: compute f_j into %xmm0.
 *   %r9 = q + 56*(j+3)  (pointer to cell j)
 * Constant registers (set up by the prologue):
 *   %xmm11 = eta, %xmm12 = 1.0, %xmm13 = 0.85, %xmm14 = 0.75,
 *   %xmm15 = 0.0, %xmm6 = abs mask, %xmm7 = 10.0, %xmm8 = 2.0
 * Clobbers %xmm0 - %xmm5.
 * ------------------------------------------------------------------ */
        .macro  FBODY
        /* dp = |p_{j+1} - p_{j-1}| */
        vmovsd    88(%r9), %xmm1            /* p_{j+1} : 32 + 56  */
        vsubsd    -24(%r9), %xmm1, %xmm1    /* p_{j-1} : 32 - 56  */
        vandpd    %xmm6, %xmm1, %xmm1       /* xmm1 = dp          */

        /* den = max(eta, |p_{j+2} - p_{j-2}|) */
        vmovsd    144(%r9), %xmm2           /* p_{j+2} : 32 + 112 */
        vsubsd    -80(%r9), %xmm2, %xmm2    /* p_{j-2} : 32 - 112 */
        vandpd    %xmm6, %xmm2, %xmm2
        vmaxsd    %xmm11, %xmm2, %xmm2

        /* b = dp/den ; a = max(0, min(1, (0.85 - b)*10)) */
        vdivsd    %xmm2, %xmm1, %xmm3
        vsubsd    %xmm3, %xmm13, %xmm3
        vmulsd    %xmm7, %xmm3, %xmm3
        vminsd    %xmm12, %xmm3, %xmm3
        vmaxsd    %xmm15, %xmm3, %xmm3      /* xmm3 = a */

        /* Z = dp/(gamma_j * p_j) ; t = min(1, (0.75 - Z)*2) */
        vmovsd    32(%r9), %xmm4            /* p_j     */
        vmulsd    40(%r9), %xmm4, %xmm4     /* gamma_j */
        vdivsd    %xmm4, %xmm1, %xmm4       /* Z       */
        vsubsd    %xmm4, %xmm14, %xmm4
        vmulsd    %xmm8, %xmm4, %xmm4
        vminsd    %xmm12, %xmm4, %xmm4      /* xmm4 = t */

        /* f = max(a, t), or 1 when u_{j+1} >= u_{j-1} */
        vmaxsd    %xmm4, %xmm3, %xmm0
        vmovsd    64(%r9), %xmm5            /* u_{j+1} : 8 + 56  */
        vcmpltsd  -48(%r9), %xmm5, %xmm5    /* u_{j-1} : 8 - 56  */
        vblendvpd %xmm5, %xmm0, %xmm12, %xmm0
        .endm

        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* constants */
        vmovapd .LCabs(%rip), %xmm6
        vmovsd  .LCi01(%rip), %xmm7
        vmovsd  .LCi05(%rip), %xmm8
        vmovsd  .LCeta(%rip), %xmm11
        vmovsd  .LCone(%rip), %xmm12
        vmovsd  .LC085(%rip), %xmm13
        vmovsd  .LC075(%rip), %xmm14
        vxorpd  %xmm15, %xmm15, %xmm15

        /* %r9 -> cell j = -1  (q + 56*(-1+3) = q + 112) */
        leaq    112(%rsi), %r9

        FBODY                               /* f_{-1} */
        vmovapd %xmm0, %xmm9
        addq    $56, %r9

        FBODY                               /* f_0 */
        vmovapd %xmm0, %xmm10
        addq    $56, %r9                    /* now points at cell 1 */

        xorq    %r8, %r8                    /* i = 0 */

/* Loop invariant at top:
 *   %xmm9 = f_{i-1}, %xmm10 = f_i, %r9 -> cell i+1, %r8 = i
 */
.Lloop:
        FBODY                               /* %xmm0 = f_{i+1} */
        vminsd  %xmm9,  %xmm10, %xmm1
        vminsd  %xmm0,  %xmm1,  %xmm1
        vmovsd  %xmm1, (%rdx,%r8,8)

        vmovapd %xmm10, %xmm9
        vmovapd %xmm0,  %xmm10
        addq    $56, %r9
        addq    $1, %r8
        cmpq    %rdi, %r8
        jl      .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .note.GNU-stack,"",@progbits

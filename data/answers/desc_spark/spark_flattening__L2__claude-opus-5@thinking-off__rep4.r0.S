    .text
    .globl spark_flattening
    .type   spark_flattening, @function

/* ---------------------------------------------------------------
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell i field v is at q[7*(i+3)+v]  ->  byte offset 56*(i+3) + 8*v
 * We bias rsi by 168 bytes so that cell i base = rsi + 56*i, with
 *      density  +0      x-vel +8     pressure +32    gamma +40
 *
 * f_j needs p_{j-2..j+2}, u_{j-1}, u_{j+1}, gamma_j, p_j.
 * j runs over [-1, n]; pressures touched span [-3, n+2] = guard range.
 * flat[i] = min(f_{i-1}, f_i, f_{i+1})
 * ---------------------------------------------------------------
 *
 * Register use:
 *   xmm0 = f_{i-1}, xmm1 = f_i, xmm2 = f_{i+1}   (rolling window)
 *   xmm9  = eta (1e-99)      xmm10 = 2.0   (1/(0.75-0.25))
 *   xmm11 = 0.75             xmm12 = 1.0
 *   xmm13 = 0.85             xmm14 = 10.0  (1/(0.85-0.75))
 *   xmm15 = abs mask         xmm8  = 0.0
 */

/* Compute f_j into \dst ; \base = pointer to cell j (rsi + 56*j).
 * Clobbers xmm3..xmm7. */
    .macro  CALC_F  base, dst
    /* dp = |p_{j+1} - p_{j-1}| */
    vmovsd  32+56(\base), %xmm3
    vsubsd  32-56(\base), %xmm3, %xmm3
    vandpd  %xmm15, %xmm3, %xmm3
    /* den = max(eta, |p_{j+2} - p_{j-2}|) */
    vmovsd  32+112(\base), %xmm4
    vsubsd  32-112(\base), %xmm4, %xmm4
    vandpd  %xmm15, %xmm4, %xmm4
    vmaxsd  %xmm9, %xmm4, %xmm4
    /* b = dp/den ; a = max(0, min(1, (0.85-b)*10)) */
    vdivsd  %xmm4, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm13, %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vminsd  %xmm12, %xmm5, %xmm5
    vmaxsd  %xmm8,  %xmm5, %xmm5            /* a */
    /* Z = dp/(gamma_j * p_j) ; t = min(1, (0.75-Z)*2) */
    vmovsd  40(\base), %xmm6
    vmulsd  32(\base), %xmm6, %xmm6
    vdivsd  %xmm6, %xmm3, %xmm6
    vsubsd  %xmm6, %xmm11, %xmm6
    vmulsd  %xmm10, %xmm6, %xmm6
    vminsd  %xmm12, %xmm6, %xmm6            /* t */
    /* f = max(a, t) */
    vmaxsd  %xmm6, %xmm5, %xmm5
    /* u_{j+1} < u_{j-1} ?  f : 1 */
    vmovsd  8+56(\base), %xmm7
    vcmpltsd 8-56(\base), %xmm7, %xmm7
    vblendvpd %xmm7, %xmm5, %xmm12, \dst
    .endm

    .align  16
spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    addq    $168, %rsi                  /* rsi -> cell 0 base */

    vxorpd  %xmm8,  %xmm8,  %xmm8       /* 0.0 */
    vmovsd  .LCone(%rip),  %xmm12
    vmovsd  .LCeta(%rip),  %xmm9
    vmovsd  .LCtwo(%rip),  %xmm10
    vmovsd  .LC075(%rip),  %xmm11
    vmovsd  .LC085(%rip),  %xmm13
    vmovsd  .LCten(%rip),  %xmm14
    vmovsd  .LCabs(%rip),  %xmm15

    leaq    -56(%rsi), %rax             /* rax -> cell -1 */
    CALC_F  %rax, %xmm0                 /* f_{-1} */
    CALC_F  %rsi, %xmm1                 /* f_0    */

    xorq    %rcx, %rcx                  /* i = 0 */
    leaq    56(%rsi), %rax              /* rax -> cell i+1 */

    .align  16
.Lloop:
    CALC_F  %rax, %xmm2                 /* f_{i+1} */
    vminsd  %xmm1, %xmm0, %xmm3
    vminsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rcx,8)
    /* slide window */
    vmovapd %xmm1, %xmm0
    vmovapd %xmm2, %xmm1
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Lret:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align  16
.LCabs: .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LCone: .double 1.0
.LCeta: .double 1e-99
.LCtwo: .double 2.0
.LC075: .double 0.75
.LC085: .double 0.85
.LCten: .double 10.0
    .section .note.GNU-stack,"",@progbits

    .text
    .globl ni_flattening
    .type ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 * rdi = n, rsi = q, rdx = flat
 *
 * q[7*(i+2)+v], v: 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 eint
 *
 * Per cell i:
 *   dp  = |p[i+1] - p[i-1]|
 *   dp2 = |p[i+2] - p[i-2]|
 *   b   = dp / max(eta, dp2)        eta = 1e-99
 *   Z   = dp / (gamma_i * p_i)
 *   a   = max(0, min(1, (0.85 - b)/0.10))
 *   f   = (u[i+1] < u[i]) ? max(a, min(1, (0.75 - Z)/0.50)) : 1
 */

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Base pointer for cell 0: q + 2*7*8 = q + 112 */
    leaq    112(%rsi), %rsi          /* rsi -> cell 0 */

    vmovsd  .LC_eta(%rip),  %xmm8    /* 1e-99 */
    vmovsd  .LC_one(%rip),  %xmm9    /* 1.0   */
    vxorpd  %xmm10, %xmm10, %xmm10   /* 0.0   */
    vmovsd  .LC_085(%rip),  %xmm11   /* 0.85  */
    vmovsd  .LC_10(%rip),   %xmm12   /* 10.0  = 1/0.10 */
    vmovsd  .LC_075(%rip),  %xmm13   /* 0.75  */
    vmovsd  .LC_2(%rip),    %xmm14   /* 2.0   = 1/0.50 */
    vmovsd  .LC_abs(%rip),  %xmm15   /* abs mask (scalar) */

    xorq    %rcx, %rcx               /* i = 0 */

.Lloop:
    /* rsi currently points at cell i (stride 56 bytes) */

    /* dp = |p[i+1] - p[i-1]| ; p offset = 32 */
    vmovsd  56+32(%rsi), %xmm0       /* p[i+1] */
    vsubsd  -56+32(%rsi), %xmm0, %xmm0
    vandpd  %xmm15, %xmm0, %xmm0     /* dp */

    /* dp2 = |p[i+2] - p[i-2]| */
    vmovsd  112+32(%rsi), %xmm1
    vsubsd  -112+32(%rsi), %xmm1, %xmm1
    vandpd  %xmm15, %xmm1, %xmm1

    /* den = max(eta, dp2) */
    vmaxsd  %xmm8, %xmm1, %xmm1

    /* b = dp / den */
    vdivsd  %xmm1, %xmm0, %xmm2      /* b */

    /* a = max(0, min(1, (0.85 - b) * 10)) */
    vsubsd  %xmm2, %xmm11, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vminsd  %xmm9,  %xmm2, %xmm2
    vmaxsd  %xmm10, %xmm2, %xmm2     /* a */

    /* u[i+1] < u[i] ?  u offset = 8 */
    vmovsd  8(%rsi), %xmm3           /* u[i] */
    vmovsd  56+8(%rsi), %xmm4        /* u[i+1] */
    vcmpltsd %xmm3, %xmm4, %xmm5     /* mask = (u[i+1] < u[i]) */

    /* Z = dp / (gamma_i * p_i) ; gamma offset = 40 */
    vmovsd  40(%rsi), %xmm6
    vmulsd  32(%rsi), %xmm6, %xmm6
    vdivsd  %xmm6, %xmm0, %xmm6      /* Z */

    /* t = min(1, (0.75 - Z) * 2) ; f0 = max(a, t) */
    vsubsd  %xmm6, %xmm13, %xmm6
    vmulsd  %xmm14, %xmm6, %xmm6
    vminsd  %xmm9,  %xmm6, %xmm6
    vmaxsd  %xmm2,  %xmm6, %xmm6     /* candidate f */

    /* f = mask ? candidate : 1.0 */
    vblendvpd %xmm5, %xmm6, %xmm9, %xmm7

    vmovsd  %xmm7, (%rdx,%rcx,8)

    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.LC_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LC_eta:
    .double 1e-99
.LC_one:
    .double 1.0
.LC_085:
    .double 0.85
.LC_10:
    .double 10.0
.LC_075:
    .double 0.75
.LC_2:
    .double 2.0

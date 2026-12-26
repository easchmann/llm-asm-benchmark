    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * rdi = n
 * rsi = s0
 * rdx = s
 * rcx = flux
 * xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 * xmm5 = smalldens, xmm6 = smalle
 */
spark_rkupdate:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Ldone

    /* theta = c3 * dt ; scale = theta / dx  (so contribution = -scale*(F+ - F-)) */
    vmulsd  %xmm0, %xmm4, %xmm7          /* xmm7 = theta = c3*dt */
    vdivsd  %xmm1, %xmm7, %xmm7          /* xmm7 = theta/dx  = scale */

    /* broadcast constants into registers we keep:
       xmm8  = a  = c1
       xmm9  = b  = c2
       xmm10 = scale
       xmm11 = smalldens
       xmm12 = smalle
       xmm13 = 0.5
    */
    vmovapd %xmm2, %xmm8
    vmovapd %xmm3, %xmm9
    vmovapd %xmm7, %xmm10
    vmovapd %xmm5, %xmm11
    vmovapd %xmm6, %xmm12
    vmovsd  .LChalf(%rip), %xmm13

    xorq    %r8, %r8                     /* i = 0 */

.Lloop:
    /* ---- load s0 cell: rho0, vx0, vy0, vz0, q0 ---- */
    vmovsd  0(%rsi), %xmm0               /* rho0 */
    vmovsd  8(%rsi), %xmm1               /* vx0 */
    vmovsd  16(%rsi), %xmm2              /* vy0 */
    vmovsd  24(%rsi), %xmm3              /* vz0 */
    vmovsd  32(%rsi), %xmm4              /* q0 */

    /* conservative U^0 */
    vmulsd  %xmm0, %xmm1, %xmm1          /* rho0*vx0 */
    vmulsd  %xmm0, %xmm2, %xmm2          /* rho0*vy0 */
    vmulsd  %xmm0, %xmm3, %xmm3          /* rho0*vz0 */
    vmulsd  %xmm0, %xmm4, %xmm4          /* rho0*q0  */

    /* U = a * U^0 */
    vmulsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm2, %xmm2
    vmulsd  %xmm8, %xmm3, %xmm3
    vmulsd  %xmm8, %xmm4, %xmm4

    /* ---- load s cell: rho, vx, vy, vz, q ---- */
    vmovsd  0(%rdx), %xmm5               /* rho */
    vmovsd  8(%rdx), %xmm6               /* vx */
    vmovsd  16(%rdx), %xmm7              /* vy */
    vmovsd  24(%rdx), %xmm14             /* vz */
    vmovsd  32(%rdx), %xmm15             /* q */

    vmulsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm7, %xmm7
    vmulsd  %xmm5, %xmm14, %xmm14
    vmulsd  %xmm5, %xmm15, %xmm15

    /* U += b * U^s */
    vmulsd  %xmm9, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    vmulsd  %xmm9, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm3, %xmm3
    vmulsd  %xmm9, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm4, %xmm4

    /* ---- flux difference: U -= scale * (F^+ - F^-) ---- */
    vmovsd  0(%rcx), %xmm5               /* F- mass */
    vsubsd  40(%rcx), %xmm5, %xmm5       /* F- - F+ */
    vmulsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    vmovsd  8(%rcx), %xmm5
    vsubsd  48(%rcx), %xmm5, %xmm5
    vmulsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    vmovsd  16(%rcx), %xmm5
    vsubsd  56(%rcx), %xmm5, %xmm5
    vmulsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  24(%rcx), %xmm5
    vsubsd  64(%rcx), %xmm5, %xmm5
    vmulsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    vmovsd  32(%rcx), %xmm5
    vsubsd  72(%rcx), %xmm5, %xmm5
    vmulsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    /* ---- primitive recovery ---- */
    /* rho+ = max(rho~, smalldens) */
    vmaxsd  %xmm11, %xmm0, %xmm0

    /* inv = 1/rho+ */
    vmovsd  .LCone(%rip), %xmm5
    vdivsd  %xmm0, %xmm5, %xmm5          /* 1/rho+ */

    vmulsd  %xmm5, %xmm1, %xmm1          /* u+x */
    vmulsd  %xmm5, %xmm2, %xmm2          /* u+y */
    vmulsd  %xmm5, %xmm3, %xmm3          /* u+z */
    vmulsd  %xmm5, %xmm4, %xmm4          /* E~/rho+ */

    /* q+ = max(smalle, E~/rho+) */
    vmaxsd  %xmm12, %xmm4, %xmm4

    /* k+ = 0.5*(ux^2+uy^2+uz^2) */
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6         /* k+ */

    /* e+ = max(smalle, q+ - k+) */
    vsubsd  %xmm6, %xmm4, %xmm6
    vmaxsd  %xmm12, %xmm6, %xmm6

    /* ---- store ---- */
    vmovsd  %xmm0, 0(%rdx)
    vmovsd  %xmm1, 8(%rdx)
    vmovsd  %xmm2, 16(%rdx)
    vmovsd  %xmm3, 24(%rdx)
    vmovsd  %xmm4, 32(%rdx)
    vmovsd  %xmm6, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    ret
    .cfi_endproc
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.LChalf:
    .quad 0x3fe0000000000000             /* 0.5 */
.LCone:
    .quad 0x3ff0000000000000             /* 1.0 */

    .section .note.GNU-stack,"",@progbits

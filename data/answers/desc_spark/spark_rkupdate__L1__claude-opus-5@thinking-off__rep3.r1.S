    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * rdi = n, rsi = s0, rdx = s, rcx = flux
 * xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 * xmm5 = smalldens, xmm6 = smalle
 */
spark_rkupdate:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Ldone

    /* stash the floors in registers that the loop never touches */
    vmovapd %xmm6, %xmm10               /* smalle    */
    vmovapd %xmm5, %xmm11               /* smalldens */

    /* coef = -c3*dt/dx */
    vdivsd  %xmm1, %xmm0, %xmm7         /* dt/dx */
    vmulsd  %xmm4, %xmm7, %xmm7         /* c3*dt/dx */
    vxorpd  %xmm8, %xmm8, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm7         /* -c3*dt/dx */

    /* broadcasts; low lane of each doubles as the scalar constant */
    vbroadcastsd %xmm2, %ymm12          /* c1   */
    vbroadcastsd %xmm3, %ymm13          /* c2   */
    vbroadcastsd %xmm7, %ymm14          /* coef */

    vmovsd  .Lhalf(%rip), %xmm15        /* 0.5 */

    xorq    %r8, %r8                    /* i = 0 */

.Lloop:
    /* state byte offset = 48*i, flux byte offset = 40*i */
    leaq    (%r8,%r8,2), %r9
    shlq    $4, %r9                     /* 48*i */
    leaq    (%r8,%r8,4), %r11
    shlq    $3, %r11                    /* 40*i */

    /* load s0 cell */
    vmovsd  (%rsi,%r9), %xmm0           /* rho0 */
    vmovupd 8(%rsi,%r9), %ymm1          /* vx0, vy0, vz0, E0 */

    /* load s cell */
    vmovsd  (%rdx,%r9), %xmm2           /* rho */
    vmovupd 8(%rdx,%r9), %ymm3          /* vx, vy, vz, E */

    /* U0[1..4] = rho0*(vx0,vy0,vz0,E0) */
    vbroadcastsd %xmm0, %ymm4
    vmulpd  %ymm4, %ymm1, %ymm1

    /* Us[1..4] = rho*(vx,vy,vz,E) */
    vbroadcastsd %xmm2, %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3

    /* dF[1..4] = flux[i+1][1..4] - flux[i][1..4] */
    vmovupd 8(%rcx,%r11), %ymm5
    vmovupd 48(%rcx,%r11), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6

    /* W[1..4] = c1*U0 + c2*Us + coef*dF */
    vmulpd  %ymm12, %ymm1, %ymm7
    vmulpd  %ymm13, %ymm3, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    vmulpd  %ymm14, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm7, %ymm7         /* ymm7 = W[1..4] */

    /* component 0 (density) */
    vmovsd  (%rcx,%r11), %xmm5          /* flux[i][0]   */
    vmovsd  40(%rcx,%r11), %xmm6        /* flux[i+1][0] */
    vsubsd  %xmm5, %xmm6, %xmm6         /* dF[0] */
    vmulsd  %xmm12, %xmm0, %xmm0        /* c1*rho0 */
    vmulsd  %xmm13, %xmm2, %xmm2        /* c2*rho  */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0         /* W[0] */

    /* rho' = max(W[0], smalldens) */
    vmaxsd  %xmm11, %xmm0, %xmm0

    /* (vx', vy', vz', E'raw) = W[1..4] / rho' */
    vbroadcastsd %xmm0, %ymm1
    vdivpd  %ymm1, %ymm7, %ymm7

    vextractf128 $1, %ymm7, %xmm2       /* [vz', E'raw] */
    vunpckhpd %xmm2, %xmm2, %xmm3       /* E'raw */
    vmaxsd  %xmm10, %xmm3, %xmm3        /* E' = max(E'raw, smalle) */

    /* ke = 0.5*(vx'^2 + vy'^2 + vz'^2) */
    vmulpd  %xmm7, %xmm7, %xmm4         /* [vx'^2, vy'^2] */
    vmulsd  %xmm2, %xmm2, %xmm5         /* vz'^2 */
    vunpckhpd %xmm4, %xmm4, %xmm6       /* vy'^2 */
    vaddsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4

    /* e' = max(E' - ke, smalle) */
    vsubsd  %xmm4, %xmm3, %xmm4
    vmaxsd  %xmm10, %xmm4, %xmm4

    /* store: rho', vx', vy', vz', E', e' */
    vmovsd  %xmm0, (%rdx,%r9)
    vmovupd %xmm7, 8(%rdx,%r9)          /* vx', vy' */
    vmovsd  %xmm2, 24(%rdx,%r9)         /* vz' */
    vmovsd  %xmm3, 32(%rdx,%r9)         /* E'  */
    vmovsd  %xmm4, 40(%rdx,%r9)         /* e'  */

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    vzeroupper
    ret
    .cfi_endproc
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3fe0000000000000     /* 0.5 */

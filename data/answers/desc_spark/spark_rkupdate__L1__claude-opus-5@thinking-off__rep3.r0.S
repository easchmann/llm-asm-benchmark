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

    /* coef = -c3*dt/dx */
    vdivsd  %xmm1, %xmm0, %xmm7         /* dt/dx */
    vmulsd  %xmm4, %xmm7, %xmm7         /* c3*dt/dx */
    vxorpd  %xmm8, %xmm8, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm7         /* -c3*dt/dx */

    vbroadcastsd %xmm2, %ymm12          /* c1 (vector) */
    vbroadcastsd %xmm3, %ymm13          /* c2 (vector) */
    vbroadcastsd %xmm7, %ymm14          /* coef (vector) */
    vmovapd      %xmm2, %xmm9           /* c1 (scalar) */
    vmovapd      %xmm3, %xmm10          /* c2 (scalar) */
    vmovapd      %xmm7, %xmm11          /* coef (scalar) */

    vmovsd  .Lhalf(%rip), %xmm15        /* 0.5 */

    xorq    %r8, %r8                    /* i = 0 */

.Lloop:
    /* state byte offset = 48*i, flux byte offset = 40*i */
    leaq    (%r8,%r8,2), %r9
    shlq    $4, %r9                     /* 48*i */
    leaq    (%r8,%r8,4), %r10
    shlq    $3, %r10                    /* 40*i */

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
    vbroadcastsd %xmm2, %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3

    /* flux differences, components 1..4 */
    vmovupd 8(%rcx,%r10), %ymm6         /* flux[i][1..4] */
    vmovupd 48(%rcx,%r10), %ymm7        /* flux[i+1][1..4] */
    vsubpd  %ymm6, %ymm7, %ymm7         /* dF[1..4] */

    /* W[1..4] = c1*U0 + c2*Us + coef*dF */
    vmulpd  %ymm12, %ymm1, %ymm8
    vmulpd  %ymm13, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm8, %ymm8
    vmulpd  %ymm14, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm8, %ymm8         /* ymm8 = W[1..4] */

    /* component 0 (density) */
    vmovsd  (%rcx,%r10), %xmm1          /* flux[i][0] */
    vmovsd  40(%rcx,%r10), %xmm3        /* flux[i+1][0] */
    vsubsd  %xmm1, %xmm3, %xmm3         /* dF[0] */
    vmulsd  %xmm9, %xmm0, %xmm0         /* c1*rho0 */
    vmulsd  %xmm10, %xmm2, %xmm2        /* c2*rho */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0         /* W[0] */

    /* rho' = max(W[0], smalldens) */
    vmaxsd  %xmm5, %xmm0, %xmm0

    /* (vx', vy', vz', E'raw) = W[1..4] / rho' */
    vbroadcastsd %xmm0, %ymm1
    vdivpd  %ymm1, %ymm8, %ymm8

    vextractf128 $1, %ymm8, %xmm2       /* [vz', E'raw] */
    vunpckhpd %xmm2, %xmm2, %xmm3       /* E'raw */
    vmaxsd  %xmm6, %xmm3, %xmm3         /* E' = max(E'raw, smalle) */

    /* kinetic energy = 0.5*(vx'^2 + vy'^2 + vz'^2) */
    vmulpd  %xmm8, %xmm8, %xmm4         /* [vx'^2, vy'^2] */
    vmulsd  %xmm2, %xmm2, %xmm7         /* vz'^2 */
    vunpckhpd %xmm4, %xmm4, %xmm1       /* vy'^2 */
    vaddsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4

    /* e' = max(E' - ke, smalle) */
    vsubsd  %xmm4, %xmm3, %xmm4
    vmaxsd  %xmm6, %xmm4, %xmm4

    /* store: rho', vx', vy', vz', E', e' */
    vmovsd  %xmm0, (%rdx,%r9)
    vmovupd %xmm8, 8(%rdx,%r9)          /* vx', vy' (low 128 bits) */
    vmovsd  %xmm2, 24(%rdx,%r9)         /* vz' */
    vmovsd  %xmm3, 32(%rdx,%r9)         /* E' */
    vmovsd  %xmm4, 40(%rdx,%r9)         /* e' */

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

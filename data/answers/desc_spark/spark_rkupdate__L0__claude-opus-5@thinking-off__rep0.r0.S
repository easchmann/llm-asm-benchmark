    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Ldone

    /* r = dt / dx */
    vdivsd  %xmm1, %xmm0, %xmm7         /* xmm7 = r */
    /* fold: c3 * -(r * (fr - fl)) = (-(c3*r)) * (fr - fl) */
    vmulsd  %xmm7, %xmm4, %xmm4         /* c3 * r */
    vxorpd  %xmm8, %xmm8, %xmm8
    vsubsd  %xmm4, %xmm8, %xmm4         /* xmm4 = -(c3*r) */

    vmovsd  .Lhalf(%rip), %xmm9         /* 0.5 */

    xorl    %eax, %eax                  /* i = 0 */

.Lloop:
    /* a = %rsi (s0 + 48*i), b = %rdx (s + 48*i),
       fl = %rcx (flux + 40*i), fr = %rcx + 40 */

    vmovsd  (%rsi), %xmm10              /* rho0 */
    vmovsd  (%rdx), %xmm12              /* rho* */

    /* ---- v = 0 : DENS ---- */
    vmulsd  %xmm2,  %xmm10, %xmm11      /* c1 * rho0 */
    vmulsd  %xmm3,  %xmm12, %xmm13      /* c2 * rho* */
    vaddsd  %xmm13, %xmm11, %xmm11
    vmovsd  40(%rcx), %xmm14
    vsubsd  (%rcx),  %xmm14, %xmm14     /* fr - fl */
    vmulsd  %xmm4,  %xmm14, %xmm14
    vaddsd  %xmm14, %xmm11, %xmm11      /* u[0] */
    vmaxsd  %xmm5,  %xmm11, %xmm0       /* rho = u0 > smalldens ? u0 : smalldens */

    /* ---- v = 1 : X-momentum ---- */
    vmulsd  8(%rsi), %xmm10, %xmm11
    vmulsd  %xmm2,   %xmm11, %xmm11
    vmulsd  8(%rdx), %xmm12, %xmm13
    vmulsd  %xmm3,   %xmm13, %xmm13
    vaddsd  %xmm13,  %xmm11, %xmm11
    vmovsd  48(%rcx), %xmm14
    vsubsd  8(%rcx),  %xmm14, %xmm14
    vmulsd  %xmm4,   %xmm14, %xmm14
    vaddsd  %xmm14,  %xmm11, %xmm11
    vdivsd  %xmm0,   %xmm11, %xmm1      /* vx */

    /* ---- v = 2 : Y-momentum ---- */
    vmulsd  16(%rsi), %xmm10, %xmm11
    vmulsd  %xmm2,    %xmm11, %xmm11
    vmulsd  16(%rdx), %xmm12, %xmm13
    vmulsd  %xmm3,    %xmm13, %xmm13
    vaddsd  %xmm13,   %xmm11, %xmm11
    vmovsd  56(%rcx), %xmm14
    vsubsd  16(%rcx), %xmm14, %xmm14
    vmulsd  %xmm4,    %xmm14, %xmm14
    vaddsd  %xmm14,   %xmm11, %xmm11
    vdivsd  %xmm0,    %xmm11, %xmm15    /* vy */

    /* ---- v = 3 : Z-momentum ---- */
    vmulsd  24(%rsi), %xmm10, %xmm11
    vmulsd  %xmm2,    %xmm11, %xmm11
    vmulsd  24(%rdx), %xmm12, %xmm13
    vmulsd  %xmm3,    %xmm13, %xmm13
    vaddsd  %xmm13,   %xmm11, %xmm11
    vmovsd  64(%rcx), %xmm14
    vsubsd  24(%rcx), %xmm14, %xmm14
    vmulsd  %xmm4,    %xmm14, %xmm14
    vaddsd  %xmm14,   %xmm11, %xmm11
    vdivsd  %xmm0,    %xmm11, %xmm8     /* vz */

    /* ---- v = 4 : total energy ---- */
    vmulsd  32(%rsi), %xmm10, %xmm11
    vmulsd  %xmm2,    %xmm11, %xmm11
    vmulsd  32(%rdx), %xmm12, %xmm13
    vmulsd  %xmm3,    %xmm13, %xmm13
    vaddsd  %xmm13,   %xmm11, %xmm11
    vmovsd  72(%rcx), %xmm14
    vsubsd  32(%rcx), %xmm14, %xmm14
    vmulsd  %xmm4,    %xmm14, %xmm14
    vaddsd  %xmm14,   %xmm11, %xmm11
    vdivsd  %xmm0,    %xmm11, %xmm11    /* e */
    vmaxsd  %xmm6,    %xmm11, %xmm11    /* e = smalle > e ? smalle : e */

    /* ei = e - 0.5*(vx^2 + vy^2 + vz^2) */
    vmulsd  %xmm1,  %xmm1,  %xmm13
    vmulsd  %xmm15, %xmm15, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm8,  %xmm8,  %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm9,  %xmm13, %xmm13      /* 0.5 * sum */
    vsubsd  %xmm13, %xmm11, %xmm13      /* ei */
    vmaxsd  %xmm6,  %xmm13, %xmm13      /* ei = smalle > ei ? smalle : ei */

    /* store results */
    vmovsd  %xmm0,  (%rdx)
    vmovsd  %xmm1,  8(%rdx)
    vmovsd  %xmm15, 16(%rdx)
    vmovsd  %xmm8,  24(%rdx)
    vmovsd  %xmm11, 32(%rdx)
    vmovsd  %xmm13, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    addq    $1,  %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret
    .cfi_endproc
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3fe0000000000000            /* 0.5 */

    .section .note.GNU-stack,"",@progbits

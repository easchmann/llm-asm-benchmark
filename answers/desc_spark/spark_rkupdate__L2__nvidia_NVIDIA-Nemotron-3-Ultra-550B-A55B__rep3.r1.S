/* spark_rkupdate implementation for x86-64 using AVX2 */
.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    /* Save callee-saved registers: rbx and xmm6-xmm15 */
    pushq   %rbx
    subq    $160, %rsp                /* space for 10 xmm registers (16 bytes each) */
    vmovapd %xmm6, 0(%rsp)
    vmovapd %xmm7, 16(%rsp)
    vmovapd %xmm8, 32(%rsp)
    vmovapd %xmm9, 48(%rsp)
    vmovapd %xmm10, 64(%rsp)
    vmovapd %xmm11, 80(%rsp)
    vmovapd %xmm12, 96(%rsp)
    vmovapd %xmm13, 112(%rsp)
    vmovapd %xmm14, 128(%rsp)
    vmovapd %xmm15, 144(%rsp)

    /* Compute factor = c3 * dt / dx */
    vmulsd  %xmm0, %xmm4, %xmm8       /* xmm8 = c3 * dt */
    vdivsd  %xmm1, %xmm8, %xmm8       /* xmm8 = factor = c3*dt/dx */

    /* Move constants to callee-saved registers */
    vmovapd %xmm2, %xmm6              /* c1 */
    vmovapd %xmm3, %xmm7              /* c2 */
    vmovapd %xmm5, %xmm9              /* smalldens */
    vmovapd 0(%rsp), %xmm10           /* smalle (original xmm6 saved at 0(%rsp)) */
    vmovsd  half(%rip), %xmm11        /* 0.5 */

    /* Loop counter */
    movq    %rdi, %rbx                /* n */
    testq   %rbx, %rbx
    jz      .Ldone                    /* if n==0, skip loop */

    /* rsi = s0, rdx = s, rcx = flux (all caller-saved) */
.Lloop:
    /* Load U0 primitives from s0 */
    vmovsd  (%rsi), %xmm0             /* rho0 */
    vmovsd  8(%rsi), %xmm1            /* vx0 */
    vmovsd  16(%rsi), %xmm2           /* vy0 */
    vmovsd  24(%rsi), %xmm3           /* vz0 */
    vmovsd  32(%rsi), %xmm4           /* q0 */

    /* Compute U0 conservative variables */
    vmulsd  %xmm0, %xmm1, %xmm1       /* rho0 * vx0 */
    vmulsd  %xmm0, %xmm2, %xmm2       /* rho0 * vy0 */
    vmulsd  %xmm0, %xmm3, %xmm3       /* rho0 * vz0 */
    vmulsd  %xmm0, %xmm4, %xmm4       /* rho0 * q0 */
    /* xmm0 = rho0 */

    /* Load Us primitives from s */
    vmovsd  (%rdx), %xmm5             /* rho_s */
    vmovsd  8(%rdx), %xmm12           /* vx_s */
    vmovsd  16(%rdx), %xmm13          /* vy_s */
    vmovsd  24(%rdx), %xmm14          /* vz_s */
    vmovsd  32(%rdx), %xmm15          /* q_s */

    /* Compute Us conservative variables */
    vmulsd  %xmm5, %xmm12, %xmm12     /* rho_s * vx_s */
    vmulsd  %xmm5, %xmm13, %xmm13     /* rho_s * vy_s */
    vmulsd  %xmm5, %xmm14, %xmm14     /* rho_s * vz_s */
    vmulsd  %xmm5, %xmm15, %xmm15     /* rho_s * q_s */
    /* xmm5 = rho_s */

    /* Combined conservative: U = c1*U0 + c2*Us */
    /* mass */
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    /* x-momentum */
    vmulsd  %xmm6, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm1, %xmm1
    /* y-momentum */
    vmulsd  %xmm6, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm2, %xmm2
    /* z-momentum */
    vmulsd  %xmm6, %xmm3, %xmm3
    vmulsd  %xmm7, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm3, %xmm3
    /* energy */
    vmulsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm7, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm4, %xmm4

    /* Now: xmm0=rho_comb, xmm1=mx_comb, xmm2=my_comb, xmm3=mz_comb, xmm4=E_comb */
    /* xmm5, xmm12, xmm13, xmm14, xmm15 are free */

    /* Flux differences: U += factor * (F+ - F-) */
    /* mass (w=0) */
    vmovsd  (%rcx), %xmm5             /* F-_mass */
    vmovsd  40(%rcx), %xmm12          /* F+_mass */
    vsubsd  %xmm5, %xmm12, %xmm5      /* F+ - F- */
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    /* x-momentum (w=1) */
    vmovsd  8(%rcx), %xmm5
    vmovsd  48(%rcx), %xmm12
    vsubsd  %xmm5, %xmm12, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    /* y-momentum (w=2) */
    vmovsd  16(%rcx), %xmm5
    vmovsd  56(%rcx), %xmm12
    vsubsd  %xmm5, %xmm12, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    /* z-momentum (w=3) */
    vmovsd  24(%rcx), %xmm5
    vmovsd  64(%rcx), %xmm12
    vsubsd  %xmm5, %xmm12, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    /* energy (w=4) */
    vmovsd  32(%rcx), %xmm5
    vmovsd  72(%rcx), %xmm12
    vsubsd  %xmm5, %xmm12, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    /* Now: xmm0=rho~, xmm1=m~_x, xmm2=m~_y, xmm3=m~_z, xmm4=E~ */

    /* rho+ = max(rho~, smalldens) */
    vmaxsd  %xmm9, %xmm0, %xmm0

    /* u+ = m~ / rho+ */
    vdivsd  %xmm0, %xmm1, %xmm1       /* u_x */
    vdivsd  %xmm0, %xmm2, %xmm2       /* u_y */
    vdivsd  %xmm0, %xmm3, %xmm3       /* u_z */

    /* q+ = E~ / rho+ */
    vdivsd  %xmm0, %xmm4, %xmm4       /* q+ */
    /* q+ = max(q+, smalle) */
    vmaxsd  %xmm10, %xmm4, %xmm4

    /* k+ = 0.5 * (u_x^2 + u_y^2 + u_z^2) */
    vmulsd  %xmm1, %xmm1, %xmm5       /* u_x^2 */
    vmulsd  %xmm2, %xmm2, %xmm12      /* u_y^2 */
    vmulsd  %xmm3, %xmm3, %xmm13      /* u_z^2 */
    vaddsd  %xmm12, %xmm5, %xmm5
    vaddsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm11, %xmm5, %xmm5      /* *0.5 */

    /* e+ = max(smalle, q+ - k+) */
    vsubsd  %xmm5, %xmm4, %xmm12      /* q+ - k+ */
    vmaxsd  %xmm10, %xmm12, %xmm12    /* e+ */

    /* Store results to s */
    vmovsd  %xmm0, (%rdx)             /* rho+ */
    vmovsd  %xmm1, 8(%rdx)            /* u_x */
    vmovsd  %xmm2, 16(%rdx)           /* u_y */
    vmovsd  %xmm3, 24(%rdx)           /* u_z */
    vmovsd  %xmm4, 32(%rdx)           /* q+ */
    vmovsd  %xmm12, 40(%rdx)          /* e+ */

    /* Advance pointers */
    addq    $48, %rsi                 /* s0: 6 doubles = 48 bytes */
    addq    $48, %rdx                 /* s: 6 doubles = 48 bytes */
    addq    $40, %rcx                 /* flux: 5 doubles = 40 bytes per face */

    decq    %rbx
    jnz     .Lloop

.Ldone:
    /* Restore callee-saved registers */
    vmovapd 0(%rsp), %xmm6
    vmovapd 16(%rsp), %xmm7
    vmovapd 32(%rsp), %xmm8
    vmovapd 48(%rsp), %xmm9
    vmovapd 64(%rsp), %xmm10
    vmovapd 80(%rsp), %xmm11
    vmovapd 96(%rsp), %xmm12
    vmovapd 112(%rsp), %xmm13
    vmovapd 128(%rsp), %xmm14
    vmovapd 144(%rsp), %xmm15
    addq    $160, %rsp
    popq    %rbx
    ret

.section .rodata
half:
    .quad   0x3FE0000000000000        /* 0.5 as double */

/* spark_rkupdate implementation for x86-64 using AVX2 */
.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    /* Arguments (System V AMD64 ABI):
       rdi = n
       rsi = s0
       rdx = s
       rcx = flux
       xmm0 = dt
       xmm1 = dx
       xmm2 = c1
       xmm3 = c2
       xmm4 = c3
       xmm5 = smalldens
       xmm6 = smalle
    */

    /* Compute factor = c3 * dt / dx */
    vmulsd  %xmm0, %xmm4, %xmm4       /* xmm4 = c3 * dt */
    vdivsd  %xmm1, %xmm4, %xmm4       /* xmm4 = factor = c3*dt/dx */

    /* Load 0.5 into xmm7 */
    vmovsd  half(%rip), %xmm7

    /* Test n */
    testq   %rdi, %rdi
    jz      .Ldone

    /* Loop over cells */
.Lloop:
    /* Load s0 cell (6 doubles, only first 5 used) */
    vmovsd  (%rsi), %xmm8             /* rho0 */
    vmovsd  8(%rsi), %xmm9            /* vx0 */
    vmovsd  16(%rsi), %xmm10          /* vy0 */
    vmovsd  24(%rsi), %xmm11          /* vz0 */
    vmovsd  32(%rsi), %xmm12          /* q0 */

    /* Compute U0 conservative variables */
    vmulsd  %xmm8, %xmm9, %xmm9       /* mx0 = rho0 * vx0 */
    vmulsd  %xmm8, %xmm10, %xmm10     /* my0 = rho0 * vy0 */
    vmulsd  %xmm8, %xmm11, %xmm11     /* mz0 = rho0 * vz0 */
    vmulsd  %xmm8, %xmm12, %xmm12     /* E0 = rho0 * q0 */
    /* xmm8 = rho0 */

    /* Load s cell */
    vmovsd  (%rdx), %xmm13            /* rho_s */
    vmovsd  8(%rdx), %xmm14           /* vx_s */
    vmovsd  16(%rdx), %xmm15          /* vy_s */
    vmovsd  24(%rdx), %xmm0           /* vz_s */
    vmovsd  32(%rdx), %xmm1           /* q_s */

    /* Compute Us conservative variables */
    vmulsd  %xmm13, %xmm14, %xmm14    /* mx_s = rho_s * vx_s */
    vmulsd  %xmm13, %xmm15, %xmm15    /* my_s = rho_s * vy_s */
    vmulsd  %xmm13, %xmm0, %xmm0      /* mz_s = rho_s * vz_s */
    vmulsd  %xmm13, %xmm1, %xmm1      /* E_s = rho_s * q_s */
    /* xmm13 = rho_s */

    /* Combine: U = c1*U0 + c2*Us */
    /* rho */
    vmulsd  %xmm2, %xmm8, %xmm8
    vmulsd  %xmm3, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm8, %xmm8
    /* mx */
    vmulsd  %xmm2, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm9, %xmm9
    /* my */
    vmulsd  %xmm2, %xmm10, %xmm10
    vmulsd  %xmm3, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm10, %xmm10
    /* mz */
    vmulsd  %xmm2, %xmm11, %xmm11
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    /* E */
    vmulsd  %xmm2, %xmm12, %xmm12
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm12, %xmm12

    /* Now xmm8=rho_comb, xmm9=mx_comb, xmm10=my_comb, xmm11=mz_comb, xmm12=E_comb */
    /* xmm13, xmm14, xmm15, xmm0, xmm1 are free */

    /* Flux differences: U -= factor * (F+ - F-) */
    /* mass (component 0) */
    vmovsd  (%rcx), %xmm13            /* F-_mass */
    vmovsd  40(%rcx), %xmm14          /* F+_mass */
    vsubsd  %xmm13, %xmm14, %xmm13    /* F+ - F- */
    vmulsd  %xmm4, %xmm13, %xmm13     /* factor * (F+ - F-) */
    vsubsd  %xmm13, %xmm8, %xmm8      /* rho_comb -= ... */

    /* x-momentum (component 1) */
    vmovsd  8(%rcx), %xmm13
    vmovsd  48(%rcx), %xmm14
    vsubsd  %xmm13, %xmm14, %xmm13
    vmulsd  %xmm4, %xmm13, %xmm13
    vsubsd  %xmm13, %xmm9, %xmm9

    /* y-momentum (component 2) */
    vmovsd  16(%rcx), %xmm13
    vmovsd  56(%rcx), %xmm14
    vsubsd  %xmm13, %xmm14, %xmm13
    vmulsd  %xmm4, %xmm13, %xmm13
    vsubsd  %xmm13, %xmm10, %xmm10

    /* z-momentum (component 3) */
    vmovsd  24(%rcx), %xmm13
    vmovsd  64(%rcx), %xmm14
    vsubsd  %xmm13, %xmm14, %xmm13
    vmulsd  %xmm4, %xmm13, %xmm13
    vsubsd  %xmm13, %xmm11, %xmm11

    /* energy (component 4) */
    vmovsd  32(%rcx), %xmm13
    vmovsd  72(%rcx), %xmm14
    vsubsd  %xmm13, %xmm14, %xmm13
    vmulsd  %xmm4, %xmm13, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12

    /* Now xmm8=rho~, xmm9=m~_x, xmm10=m~_y, xmm11=m~_z, xmm12=E~ */

    /* rho+ = max(rho~, smalldens) */
    vmaxsd  %xmm5, %xmm8, %xmm8

    /* u+ = m~ / rho+ */
    vdivsd  %xmm8, %xmm9, %xmm9       /* u_x */
    vdivsd  %xmm8, %xmm10, %xmm10     /* u_y */
    vdivsd  %xmm8, %xmm11, %xmm11     /* u_z */

    /* q+ = E~ / rho+ */
    vdivsd  %xmm8, %xmm12, %xmm12     /* q+ */
    vmaxsd  %xmm6, %xmm12, %xmm12     /* q+ = max(q+, smalle) */

    /* k+ = 0.5 * (u_x^2 + u_y^2 + u_z^2) */
    vmulsd  %xmm9, %xmm9, %xmm13      /* u_x^2 */
    vmulsd  %xmm10, %xmm10, %xmm14    /* u_y^2 */
    vmulsd  %xmm11, %xmm11, %xmm15    /* u_z^2 */
    vaddsd  %xmm14, %xmm13, %xmm13
    vaddsd  %xmm15, %xmm13, %xmm13
    vmulsd  %xmm7, %xmm13, %xmm13     /* k+ = 0.5 * sum */

    /* e+ = max(smalle, q+ - k+) */
    vsubsd  %xmm13, %xmm12, %xmm13    /* q+ - k+ */
    vmaxsd  %xmm6, %xmm13, %xmm13     /* e+ */

    /* Store results to s */
    vmovsd  %xmm8, (%rdx)             /* rho+ */
    vmovsd  %xmm9, 8(%rdx)            /* u_x */
    vmovsd  %xmm10, 16(%rdx)          /* u_y */
    vmovsd  %xmm11, 24(%rdx)          /* u_z */
    vmovsd  %xmm12, 32(%rdx)          /* q+ */
    vmovsd  %xmm13, 40(%rdx)          /* e+ */

    /* Advance pointers */
    addq    $48, %rsi                 /* s0: 6 doubles = 48 bytes */
    addq    $48, %rdx                 /* s: 6 doubles = 48 bytes */
    addq    $40, %rcx                 /* flux: 5 doubles = 40 bytes per face */

    /* Decrement counter and loop */
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

.section .rodata
half:
    .quad   0x3FE0000000000000        /* 0.5 as double */

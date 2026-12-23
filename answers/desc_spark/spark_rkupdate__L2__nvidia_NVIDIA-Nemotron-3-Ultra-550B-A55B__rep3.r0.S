/* spark_rkupdate implementation for x86-64 using AVX2 */
.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    /* Save callee-saved register */
    pushq   %rbx

    /* Compute factor = c3 * dt / dx */
    vmulsd  %xmm4, %xmm0, %xmm9       /* xmm9 = c3 * dt */
    vdivsd  %xmm1, %xmm9, %xmm9       /* xmm9 = factor = c3*dt/dx */

    /* Move constants to registers that survive the loop */
    vmovsd  %xmm2, %xmm7              /* c1 */
    vmovsd  %xmm3, %xmm8              /* c2 */
    vmovsd  %xmm5, %xmm10             /* smalldens */
    vmovsd  %xmm6, %xmm11             /* smalle */

    /* Load 0.5 constant */
    vmovsd  half(%rip), %xmm12        /* 0.5 */

    /* Loop counter */
    movq    %rdi, %rbx                /* n */
    testq   %rbx, %rbx
    jz      1f                        /* if n==0, skip loop */

    /* rsi = s0, rdx = s, rcx = flux (all caller-saved) */
2:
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
    vmovsd  8(%rdx), %xmm6            /* vx_s */
    vmovsd  16(%rdx), %xmm13          /* vy_s */
    vmovsd  24(%rdx), %xmm14          /* vz_s */
    vmovsd  32(%rdx), %xmm15          /* q_s */

    /* Compute Us conservative variables */
    vmulsd  %xmm5, %xmm6, %xmm6       /* rho_s * vx_s */
    vmulsd  %xmm5, %xmm13, %xmm13     /* rho_s * vy_s */
    vmulsd  %xmm5, %xmm14, %xmm14     /* rho_s * vz_s */
    vmulsd  %xmm5, %xmm15, %xmm15     /* rho_s * q_s */
    /* xmm5 = rho_s */

    /* Component 0: mass */
    vmulsd  %xmm7, %xmm0, %xmm0       /* c1 * U0_0 */
    vmulsd  %xmm8, %xmm5, %xmm5       /* c2 * Us_0 */
    vaddsd  %xmm5, %xmm0, %xmm0       /* xmm0 = c1*U0 + c2*Us, xmm5 free */
    vmovsd  (%rcx), %xmm5             /* F_minus_0 */
    vsubsd  %xmm5, 40(%rcx), %xmm5    /* F_minus_0 - F_plus_0 */
    vmulsd  %xmm9, %xmm5, %xmm5       /* factor * diff */
    vaddsd  %xmm5, %xmm0, %xmm0       /* U_0 = rho~ */

    /* Component 1: x-momentum */
    vmulsd  %xmm7, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    vmovsd  8(%rcx), %xmm6
    vsubsd  %xmm6, 48(%rcx), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1

    /* Component 2: y-momentum */
    vmulsd  %xmm7, %xmm2, %xmm2
    vmulsd  %xmm8, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm2, %xmm2
    vmovsd  16(%rcx), %xmm13
    vsubsd  %xmm13, 56(%rcx), %xmm13
    vmulsd  %xmm9, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm2, %xmm2

    /* Component 3: z-momentum */
    vmulsd  %xmm7, %xmm3, %xmm3
    vmulsd  %xmm8, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm3, %xmm3
    vmovsd  24(%rcx), %xmm14
    vsubsd  %xmm14, 64(%rcx), %xmm14
    vmulsd  %xmm9, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm3, %xmm3

    /* Component 4: energy */
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm8, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm4, %xmm4
    vmovsd  32(%rcx), %xmm15
    vsubsd  %xmm15, 72(%rcx), %xmm15
    vmulsd  %xmm9, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm4, %xmm4

    /* Now: xmm0=rho~, xmm1=m~_x, xmm2=m~_y, xmm3=m~_z, xmm4=E~ */

    /* rho+ = max(rho~, smalldens) */
    vmaxsd  %xmm10, %xmm0, %xmm0

    /* u+ = m~ / rho+ */
    vdivsd  %xmm1, %xmm0, %xmm1       /* u_x */
    vdivsd  %xmm2, %xmm0, %xmm2       /* u_y */
    vdivsd  %xmm3, %xmm0, %xmm3       /* u_z */

    /* q+ = E~ / rho+ */
    vdivsd  %xmm4, %xmm0, %xmm4       /* q+ */
    /* q+ = max(q+, smalle) */
    vmaxsd  %xmm11, %xmm4, %xmm4

    /* k+ = 0.5 * (u_x^2 + u_y^2 + u_z^2) */
    vmulsd  %xmm1, %xmm1, %xmm5       /* u_x^2 */
    vmulsd  %xmm2, %xmm2, %xmm6       /* u_y^2 */
    vmulsd  %xmm3, %xmm3, %xmm13      /* u_z^2 */
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5      /* *0.5 */

    /* e+ = q+ - k+ */
    vsubsd  %xmm5, %xmm4, %xmm6       /* e+ = q+ - k+ */
    /* e+ = max(e+, smalle) */
    vmaxsd  %xmm11, %xmm6, %xmm6

    /* Store results to s */
    vmovsd  %xmm0, (%rdx)             /* rho+ */
    vmovsd  %xmm1, 8(%rdx)            /* u_x */
    vmovsd  %xmm2, 16(%rdx)           /* u_y */
    vmovsd  %xmm3, 24(%rdx)           /* u_z */
    vmovsd  %xmm4, 32(%rdx)           /* q+ */
    vmovsd  %xmm6, 40(%rdx)           /* e+ */

    /* Advance pointers */
    addq    $48, %rsi                 /* s0: 6 doubles = 48 bytes */
    addq    $48, %rdx                 /* s: 6 doubles = 48 bytes */
    addq    $40, %rcx                 /* flux: 5 doubles = 40 bytes per face */

    decq    %rbx
    jnz     2b

1:
    popq    %rbx
    ret

.section .rodata
half:
    .quad   0x3FE0000000000000        /* 0.5 as double */

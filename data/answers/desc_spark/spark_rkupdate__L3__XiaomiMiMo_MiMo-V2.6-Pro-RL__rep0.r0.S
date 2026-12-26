/*
 * spark_rkupdate(n, s0, s, flux, dt, dx, c1, c2, c3, smalldens, smalle)
 *
 * System V AMD64 call convention:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Cell layout (6 doubles per cell):
 *   0: density, 1: vx, 2: vy, 3: vz, 4: E (total / mass), 5: e (internal / mass)
 *
 * Flux layout (5 doubles per face), faces 0..n:
 *   0: mass, 1: x-momentum, 2: y-momentum, 3: z-momentum, 4: energy
 *
 * Register allocation inside the loop:
 *   xmm0..xmm4  : the five accumulated conserved components
 *   xmm5..xmm9  : temporaries
 *   xmm10 = 0.5, xmm11 = c1, xmm12 = c2, xmm13 = c3*dt/dx,
 *   xmm14 = smalldens, xmm15 = smalle
 */

    .text
    .p2align 4
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* xmm7  = dt/dx , xmm13 = c3 * (dt/dx) */
    vdivsd  %xmm1, %xmm0, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm13

    /* keep the constants in high registers */
    vmovapd %xmm2, %xmm11                 /* c1        */
    vmovapd %xmm3, %xmm12                 /* c2        */
    vmovapd %xmm5, %xmm14                 /* smalldens */
    vmovapd %xmm6, %xmm15                 /* smalle    */
    vmovsd  .LC0(%rip), %xmm10            /* 0.5       */

    .p2align 4
.Lloop:
    /* ---- c1 * conserved values built from s0 ---- */
    vmovsd  (%rsi), %xmm0                 /* rho0        */
    vmulsd  8(%rsi), %xmm0, %xmm1         /* rho0*vx0    */
    vmulsd  16(%rsi), %xmm0, %xmm2        /* rho0*vy0    */
    vmulsd  24(%rsi), %xmm0, %xmm3        /* rho0*vz0    */
    vmulsd  32(%rsi), %xmm0, %xmm4        /* rho0*E0     */
    vmulsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm1, %xmm1
    vmulsd  %xmm11, %xmm2, %xmm2
    vmulsd  %xmm11, %xmm3, %xmm3
    vmulsd  %xmm11, %xmm4, %xmm4

    /* ---- add c2 * conserved values built from s ---- */
    vmovsd  (%rdx), %xmm5                 /* rho         */
    vmulsd  8(%rdx), %xmm5, %xmm6         /* rho*vx      */
    vmulsd  16(%rdx), %xmm5, %xmm7        /* rho*vy      */
    vmulsd  24(%rdx), %xmm5, %xmm8        /* rho*vz      */
    vmulsd  32(%rdx), %xmm5, %xmm9        /* rho*E       */
    vmulsd  %xmm12, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm7, %xmm7
    vmulsd  %xmm12, %xmm8, %xmm8
    vmulsd  %xmm12, %xmm9, %xmm9
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm8, %xmm3, %xmm3
    vaddsd  %xmm9, %xmm4, %xmm4

    /* ---- subtract c3*dt/dx * (flux[face i+1] - flux[face i]) ---- */
    vmovsd  40(%rcx), %xmm5
    vsubsd  (%rcx), %xmm5, %xmm5
    vmovsd  48(%rcx), %xmm6
    vsubsd  8(%rcx), %xmm6, %xmm6
    vmovsd  56(%rcx), %xmm7
    vsubsd  16(%rcx), %xmm7, %xmm7
    vmovsd  64(%rcx), %xmm8
    vsubsd  24(%rcx), %xmm8, %xmm8
    vmovsd  72(%rcx), %xmm9
    vsubsd  32(%rcx), %xmm9, %xmm9
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm7, %xmm7
    vmulsd  %xmm13, %xmm8, %xmm8
    vmulsd  %xmm13, %xmm9, %xmm9
    vsubsd  %xmm5, %xmm0, %xmm0
    vsubsd  %xmm6, %xmm1, %xmm1
    vsubsd  %xmm7, %xmm2, %xmm2
    vsubsd  %xmm8, %xmm3, %xmm3
    vsubsd  %xmm9, %xmm4, %xmm4

    /* ---- new primitive variables ---- */
    vmaxsd  %xmm14, %xmm0, %xmm0          /* rho = max(mass, smalldens) */
    vdivsd  %xmm0, %xmm1, %xmm1           /* vx = mx / rho               */
    vdivsd  %xmm0, %xmm2, %xmm2           /* vy = my / rho               */
    vdivsd  %xmm0, %xmm3, %xmm3           /* vz = mz / rho               */
    vdivsd  %xmm0, %xmm4, %xmm4           /* E  = energy / rho           */
    vmaxsd  %xmm15, %xmm4, %xmm4          /* E >= smalle                 */

    vmulsd  %xmm1, %xmm1, %xmm5           /* vx^2 */
    vmulsd  %xmm2, %xmm2, %xmm6           /* vy^2 */
    vmulsd  %xmm3, %xmm3, %xmm7           /* vz^2 */
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5
    vmulsd  %xmm10, %xmm5, %xmm5          /* 0.5 * |v|^2 */
    vsubsd  %xmm5, %xmm4, %xmm8           /* e = E - 0.5*|v|^2 */
    vmaxsd  %xmm15, %xmm8, %xmm8          /* e >= smalle */

    /* ---- store the updated cell ---- */
    vmovsd  %xmm0, (%rdx)
    vmovsd  %xmm1, 8(%rdx)
    vmovsd  %xmm2, 16(%rdx)
    vmovsd  %xmm3, 24(%rdx)
    vmovsd  %xmm4, 32(%rdx)
    vmovsd  %xmm8, 40(%rdx)

    /* ---- next cell ---- */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.LC0:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

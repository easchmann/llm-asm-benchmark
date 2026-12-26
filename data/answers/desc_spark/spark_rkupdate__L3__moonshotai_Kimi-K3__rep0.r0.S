/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V calling convention:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * State layout per cell i (6 doubles): rho, u, v, w, E, e
 * Flux layout per face f (5 doubles): mass, px, py, pz, energy
 */
    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    movq    %rdi, %r10              /* cell counter (n >= 1) */
    xorl    %eax, %eax              /* byte offset into s0 / s (48 per cell) */
    movq    %rcx, %r9               /* pointer to left face of current cell */

    divsd   %xmm1, %xmm0            /* xmm0 = dt / dx */
    mulsd   %xmm0, %xmm4            /* xmm4 = factor = c3 * (dt / dx) */
    movsd   .LC_half(%rip), %xmm15  /* xmm15 = 0.5 */

    .p2align 4
.Lcell_loop:
    /* ---- build conserved values from s0, scaled by c1 (in xmm2) ---- */
    movsd   0(%rsi,%rax), %xmm8     /* rho0 */
    movsd   %xmm8, %xmm10
    mulsd   8(%rsi,%rax), %xmm10    /* mx0 = rho0 * u0 */
    movsd   %xmm8, %xmm11
    mulsd   16(%rsi,%rax), %xmm11   /* my0 = rho0 * v0 */
    movsd   %xmm8, %xmm12
    mulsd   24(%rsi,%rax), %xmm12   /* mz0 = rho0 * w0 */
    movsd   %xmm8, %xmm13
    mulsd   32(%rsi,%rax), %xmm13   /* E0c = rho0 * E0 */

    mulsd   %xmm2, %xmm8            /* c1 * rho0 */
    mulsd   %xmm2, %xmm10
    mulsd   %xmm2, %xmm11
    mulsd   %xmm2, %xmm12
    mulsd   %xmm2, %xmm13

    /* ---- add c2 (in xmm3) times conserved values from s ---- */
    movsd   0(%rdx,%rax), %xmm9     /* rho */
    movsd   %xmm9, %xmm14
    mulsd   8(%rdx,%rax), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm10          /* c1*mx0 + c2*mx */
    movsd   %xmm9, %xmm14
    mulsd   16(%rdx,%rax), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm11          /* c1*my0 + c2*my */
    movsd   %xmm9, %xmm14
    mulsd   24(%rdx,%rax), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm12          /* c1*mz0 + c2*mz */
    movsd   %xmm9, %xmm14
    mulsd   32(%rdx,%rax), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13          /* c1*E0c + c2*Ec */
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8            /* c1*rho0 + c2*rho */

    /* ---- subtract factor * (flux[face i+1] - flux[face i]) ---- */
    movsd   40(%r9), %xmm1
    subsd   0(%r9), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm8            /* mass */

    movsd   48(%r9), %xmm1
    subsd   8(%r9), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm10           /* x-momentum */

    movsd   56(%r9), %xmm1
    subsd   16(%r9), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm11           /* y-momentum */

    movsd   64(%r9), %xmm1
    subsd   24(%r9), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm12           /* z-momentum */

    movsd   72(%r9), %xmm1
    subsd   32(%r9), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm13           /* total energy (conserved) */

    /* ---- new density, floored at smalldens ---- */
    maxsd   %xmm5, %xmm8            /* newrho */

    /* ---- new velocities: momenta / newrho ---- */
    movsd   %xmm10, %xmm14
    divsd   %xmm8, %xmm14           /* ux */
    movsd   %xmm11, %xmm0
    divsd   %xmm8, %xmm0            /* uy */
    movsd   %xmm12, %xmm1
    divsd   %xmm8, %xmm1            /* uz */

    /* ---- new total energy per mass, floored at smalle ---- */
    divsd   %xmm8, %xmm13           /* E = Et / newrho */
    maxsd   %xmm6, %xmm13           /* E >= smalle */

    /* ---- new internal energy per mass ---- */
    movsd   %xmm14, %xmm7
    mulsd   %xmm14, %xmm7           /* ux^2 */
    movsd   %xmm0, %xmm9
    mulsd   %xmm0, %xmm9            /* uy^2 */
    addsd   %xmm9, %xmm7
    movsd   %xmm1, %xmm9
    mulsd   %xmm1, %xmm9            /* uz^2 */
    addsd   %xmm9, %xmm7
    mulsd   %xmm15, %xmm7           /* 0.5 * |v|^2 */
    movsd   %xmm13, %xmm9
    subsd   %xmm7, %xmm9            /* e = E - kinetic */
    maxsd   %xmm6, %xmm9            /* e >= smalle */

    /* ---- store the six new state values ---- */
    movsd   %xmm8,  0(%rdx,%rax)    /* density */
    movsd   %xmm14, 8(%rdx,%rax)    /* x-velocity */
    movsd   %xmm0,  16(%rdx,%rax)   /* y-velocity */
    movsd   %xmm1,  24(%rdx,%rax)   /* z-velocity */
    movsd   %xmm13, 32(%rdx,%rax)   /* total energy per mass */
    movsd   %xmm9,  40(%rdx,%rax)   /* internal energy per mass */

    addq    $48, %rax               /* next cell in s0 / s */
    addq    $40, %r9                /* next left face in flux */
    decq    %r10
    jne     .Lcell_loop

    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

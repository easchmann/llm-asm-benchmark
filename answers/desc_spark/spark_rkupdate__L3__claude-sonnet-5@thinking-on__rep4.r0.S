/* call-id: 878346 */
    .section .rodata
    .align 8
half:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args:  rdi = n, rsi = s0, rdx = s, rcx = flux
 * FP args:       xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
 *                xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
 */
spark_rkupdate:
    /* coef = c3 * dt / dx */
    divsd   %xmm1, %xmm0        /* xmm0 = dt/dx */
    mulsd   %xmm4, %xmm0        /* xmm0 = c3*dt/dx = coef */

    movsd   %xmm0, %xmm12       /* xmm12 = coef */
    movsd   %xmm2, %xmm10       /* xmm10 = c1 */
    movsd   %xmm3, %xmm11       /* xmm11 = c2 */
    movsd   %xmm5, %xmm13       /* xmm13 = smalldens */
    movsd   %xmm6, %xmm14       /* xmm14 = smalle */

.Lloop:
    /* load s0 cell values: density, vx, vy, vz, etot */
    movsd   (%rsi),   %xmm0
    movsd   8(%rsi),  %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movsd   32(%rsi), %xmm4

    /* convert velocities/energy to momentum/energy (per unit vol) */
    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm2
    mulsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm4

    /* multiply by c1 */
    mulsd   %xmm10, %xmm0
    mulsd   %xmm10, %xmm1
    mulsd   %xmm10, %xmm2
    mulsd   %xmm10, %xmm3
    mulsd   %xmm10, %xmm4

    /* load s cell values: density, vx, vy, vz, etot */
    movsd   (%rdx),   %xmm5
    movsd   8(%rdx),  %xmm6
    movsd   16(%rdx), %xmm7
    movsd   24(%rdx), %xmm8
    movsd   32(%rdx), %xmm9

    mulsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm8
    mulsd   %xmm5, %xmm9

    mulsd   %xmm11, %xmm5
    mulsd   %xmm11, %xmm6
    mulsd   %xmm11, %xmm7
    mulsd   %xmm11, %xmm8
    mulsd   %xmm11, %xmm9

    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm1
    addsd   %xmm7, %xmm2
    addsd   %xmm8, %xmm3
    addsd   %xmm9, %xmm4

    /* flux difference: right face (rcx+40) minus left face (rcx) */
    movsd   40(%rcx), %xmm5
    movsd   48(%rcx), %xmm6
    movsd   56(%rcx), %xmm7
    movsd   64(%rcx), %xmm8
    movsd   72(%rcx), %xmm9

    subsd   (%rcx),   %xmm5
    subsd   8(%rcx),  %xmm6
    subsd   16(%rcx), %xmm7
    subsd   24(%rcx), %xmm8
    subsd   32(%rcx), %xmm9

    mulsd   %xmm12, %xmm5
    mulsd   %xmm12, %xmm6
    mulsd   %xmm12, %xmm7
    mulsd   %xmm12, %xmm8
    mulsd   %xmm12, %xmm9

    subsd   %xmm5, %xmm0
    subsd   %xmm6, %xmm1
    subsd   %xmm7, %xmm2
    subsd   %xmm8, %xmm3
    subsd   %xmm9, %xmm4

    /* xmm0 = conserved density, xmm1..3 = momentum, xmm4 = energy */

    maxsd   %xmm13, %xmm0       /* new density = max(density, smalldens) */

    divsd   %xmm0, %xmm1        /* new vx */
    divsd   %xmm0, %xmm2        /* new vy */
    divsd   %xmm0, %xmm3        /* new vz */

    divsd   %xmm0, %xmm4        /* etot = energy/density */
    maxsd   %xmm14, %xmm4       /* new etot = max(etot, smalle) */

    /* velocity squared magnitude */
    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5

    mulsd   half(%rip), %xmm5   /* 0.5 * velsq */

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6        /* eint = etot - 0.5*velsq */
    maxsd   %xmm14, %xmm6       /* new eint = max(eint, smalle) */

    /* store results */
    movsd   %xmm0, (%rdx)
    movsd   %xmm1, 8(%rdx)
    movsd   %xmm2, 16(%rdx)
    movsd   %xmm3, 24(%rdx)
    movsd   %xmm4, 32(%rdx)
    movsd   %xmm6, 40(%rdx)

    add     $48, %rsi
    add     $48, %rdx
    add     $40, %rcx

    dec     %rdi
    jnz     .Lloop

    ret

    .size spark_rkupdate, . - spark_rkupdate

/* x86-64 SysV implementation of spark_rkupdate
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle);
 *
 * Integer args: n -> rdi, s0 -> rsi, s -> rdx, flux -> rcx
 * FP args:      dt -> xmm0, dx -> xmm1, c1 -> xmm2, c2 -> xmm3, c3 -> xmm4,
 *               smalldens -> xmm5, smalle -> xmm6
 */

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    /* r = dt / dx */
    divsd   %xmm1, %xmm0

    /* keep constants resident for the whole loop */
    movapd  %xmm0, %xmm8    /* r */
    movapd  %xmm2, %xmm9    /* c1 */
    movapd  %xmm3, %xmm10   /* c2 */
    movapd  %xmm4, %xmm11   /* c3 */
    movapd  %xmm5, %xmm12   /* smalldens */
    movapd  %xmm6, %xmm13   /* smalle */

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   (%rsi), %xmm14      /* a_dens */
    movsd   (%rdx), %xmm15      /* b_dens (old s value) */

    /* ---- v = 0 : DENS ---- */
    movapd  %xmm14, %xmm0
    mulsd   %xmm9, %xmm0        /* c1*u0_0 */
    movapd  %xmm15, %xmm5
    mulsd   %xmm10, %xmm5       /* c2*us_0 */
    addsd   %xmm5, %xmm0
    movsd   40(%rcx), %xmm6     /* fr[0] */
    subsd   (%rcx), %xmm6       /* fr[0]-fl[0] */
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    subsd   %xmm6, %xmm0        /* u[0] */

    /* ---- v = 1 : VELX ---- */
    movsd   8(%rsi), %xmm1
    mulsd   %xmm14, %xmm1       /* u0_1 */
    mulsd   %xmm9, %xmm1        /* c1*u0_1 */
    movsd   8(%rdx), %xmm5
    mulsd   %xmm15, %xmm5       /* us_1 */
    mulsd   %xmm10, %xmm5       /* c2*us_1 */
    addsd   %xmm5, %xmm1
    movsd   48(%rcx), %xmm6
    subsd   8(%rcx), %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    subsd   %xmm6, %xmm1        /* u[1] */

    /* ---- v = 2 : VELY ---- */
    movsd   16(%rsi), %xmm2
    mulsd   %xmm14, %xmm2
    mulsd   %xmm9, %xmm2
    movsd   16(%rdx), %xmm5
    mulsd   %xmm15, %xmm5
    mulsd   %xmm10, %xmm5
    addsd   %xmm5, %xmm2
    movsd   56(%rcx), %xmm6
    subsd   16(%rcx), %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    subsd   %xmm6, %xmm2        /* u[2] */

    /* ---- v = 3 : VELZ ---- */
    movsd   24(%rsi), %xmm3
    mulsd   %xmm14, %xmm3
    mulsd   %xmm9, %xmm3
    movsd   24(%rdx), %xmm5
    mulsd   %xmm15, %xmm5
    mulsd   %xmm10, %xmm5
    addsd   %xmm5, %xmm3
    movsd   64(%rcx), %xmm6
    subsd   24(%rcx), %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    subsd   %xmm6, %xmm3        /* u[3] */

    /* ---- v = 4 : ENER ---- */
    movsd   32(%rsi), %xmm4
    mulsd   %xmm14, %xmm4
    mulsd   %xmm9, %xmm4
    movsd   32(%rdx), %xmm5
    mulsd   %xmm15, %xmm5
    mulsd   %xmm10, %xmm5
    addsd   %xmm5, %xmm4
    movsd   72(%rcx), %xmm6
    subsd   32(%rcx), %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    subsd   %xmm6, %xmm4        /* u[4] */

    /* now xmm0..xmm4 hold u[0..4] */
    maxsd   %xmm12, %xmm0       /* rho = max(u0, smalldens) */

    divsd   %xmm0, %xmm1        /* vx = u1/rho */
    divsd   %xmm0, %xmm2        /* vy = u2/rho */
    divsd   %xmm0, %xmm3        /* vz = u3/rho */
    divsd   %xmm0, %xmm4        /* e_raw = u4/rho */

    maxsd   %xmm13, %xmm4       /* e = max(e_raw, smalle) */

    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5        /* vx*vx */
    movapd  %xmm2, %xmm6
    mulsd   %xmm2, %xmm6        /* vy*vy */
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7        /* vz*vz */
    addsd   %xmm7, %xmm5
    mulsd   .LC_half(%rip), %xmm5   /* 0.5*(vx^2+vy^2+vz^2) */

    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6        /* ei_raw = e - 0.5*sumsq */
    maxsd   %xmm13, %xmm6       /* ei = max(ei_raw, smalle) */

    movsd   %xmm0, (%rdx)
    movsd   %xmm1, 8(%rdx)
    movsd   %xmm2, 16(%rdx)
    movsd   %xmm3, 24(%rdx)
    movsd   %xmm4, 32(%rdx)
    movsd   %xmm6, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

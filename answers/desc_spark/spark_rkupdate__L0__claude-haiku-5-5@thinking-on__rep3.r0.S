/* spark_rkupdate: x86-64 SysV, GNU as (AT&T), SSE2 only. */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/*
 * rdi = n, rsi = s0, rdx = s, rcx = flux
 * xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 * xmm5 = smalldens, xmm6 = smalle
 *
 * Persistent registers:
 *   xmm8  = c1
 *   xmm9  = c2
 *   xmm10 = -c3   (c3 * -(t) == (-c3) * t exactly)
 *   xmm11 = smalldens
 *   xmm12 = smalle
 *   xmm13 = r = dt/dx
 *   xmm14 = 0.5
 *
 * Per cell: u[0..4] live in xmm0..xmm4 (computed from s0 and s
 * before any store to s, since s is read in place).
 */
spark_rkupdate:
    testq %rdi, %rdi
    jle   .Ldone

    movapd %xmm0, %xmm13
    divsd  %xmm1, %xmm13            /* r = dt / dx */
    movapd %xmm2, %xmm8             /* c1 */
    movapd %xmm3, %xmm9             /* c2 */
    pcmpeqd %xmm15, %xmm15
    psllq   $63, %xmm15             /* sign-bit mask */
    movapd %xmm4, %xmm10
    xorpd  %xmm15, %xmm10           /* -c3 */
    movapd %xmm5, %xmm11            /* smalldens */
    movapd %xmm6, %xmm12            /* smalle */
    movsd  .Lhalf(%rip), %xmm14     /* 0.5 */

.Lloop:
    /* ---- u[0] (density) ---- */
    movsd   0(%rsi), %xmm5          /* rho0 */
    mulsd   %xmm8, %xmm5            /* c1*u0 */
    movsd   0(%rdx), %xmm6          /* rho_s */
    mulsd   %xmm9, %xmm6            /* c2*us */
    addsd   %xmm6, %xmm5
    movsd   40(%rcx), %xmm6         /* fr[0] */
    subsd   0(%rcx), %xmm6          /* fr[0]-fl[0] */
    mulsd   %xmm13, %xmm6           /* r*(...) */
    mulsd   %xmm10, %xmm6           /* c3*(-(...)) */
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm0

    /* ---- u[1] (x-momentum) ---- */
    movsd   0(%rsi), %xmm5
    mulsd   8(%rsi), %xmm5          /* rho0*vx0 */
    mulsd   %xmm8, %xmm5
    movsd   0(%rdx), %xmm6
    mulsd   8(%rdx), %xmm6          /* rho_s*vx_s */
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm5
    movsd   48(%rcx), %xmm6         /* fr[1] */
    subsd   8(%rcx), %xmm6          /* fr[1]-fl[1] */
    mulsd   %xmm13, %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm1

    /* ---- u[2] (y-momentum) ---- */
    movsd   0(%rsi), %xmm5
    mulsd   16(%rsi), %xmm5
    mulsd   %xmm8, %xmm5
    movsd   0(%rdx), %xmm6
    mulsd   16(%rdx), %xmm6
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm5
    movsd   56(%rcx), %xmm6         /* fr[2] */
    subsd   16(%rcx), %xmm6
    mulsd   %xmm13, %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm2

    /* ---- u[3] (z-momentum) ---- */
    movsd   0(%rsi), %xmm5
    mulsd   24(%rsi), %xmm5
    mulsd   %xmm8, %xmm5
    movsd   0(%rdx), %xmm6
    mulsd   24(%rdx), %xmm6
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm5
    movsd   64(%rcx), %xmm6         /* fr[3] */
    subsd   24(%rcx), %xmm6
    mulsd   %xmm13, %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm3

    /* ---- u[4] (energy) ---- */
    movsd   0(%rsi), %xmm5
    mulsd   32(%rsi), %xmm5         /* rho0*E0 */
    mulsd   %xmm8, %xmm5
    movsd   0(%rdx), %xmm6
    mulsd   32(%rdx), %xmm6         /* rho_s*E_s */
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm5
    movsd   72(%rcx), %xmm6         /* fr[4] */
    subsd   32(%rcx), %xmm6
    mulsd   %xmm13, %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm4

    /* ---- rho = u0 > smalldens ? u0 : smalldens ---- */
    maxsd   %xmm11, %xmm0           /* xmm0 = xmm0>xmm11 ? xmm0 : xmm11 */

    /* ---- velocities ---- */
    divsd   %xmm0, %xmm1            /* vx */
    divsd   %xmm0, %xmm2            /* vy */
    divsd   %xmm0, %xmm3            /* vz */

    /* ---- e = smalle > e ? smalle : e ---- */
    divsd   %xmm0, %xmm4            /* e = u4/rho */
    movapd  %xmm12, %xmm5
    maxsd   %xmm4, %xmm5            /* xmm5 = smalle>e ? smalle : e */

    /* ---- ei = e - 0.5*(vx*vx + vy*vy + vz*vz) ---- */
    movapd  %xmm1, %xmm6
    mulsd   %xmm1, %xmm6            /* vx*vx */
    movapd  %xmm2, %xmm7
    mulsd   %xmm2, %xmm7            /* vy*vy */
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7            /* vz*vz */
    addsd   %xmm7, %xmm6
    mulsd   %xmm14, %xmm6           /* 0.5*S */
    movapd  %xmm5, %xmm7
    subsd   %xmm6, %xmm7            /* ei = e - 0.5*S */

    /* ---- eint = smalle > ei ? smalle : ei ---- */
    movapd  %xmm12, %xmm6
    maxsd   %xmm7, %xmm6

    /* ---- stores ---- */
    movsd   %xmm0, 0(%rdx)          /* DENS */
    movsd   %xmm1, 8(%rdx)          /* VELX */
    movsd   %xmm2, 16(%rdx)         /* VELY */
    movsd   %xmm3, 24(%rdx)         /* VELZ */
    movsd   %xmm5, 32(%rdx)         /* ENER */
    movsd   %xmm6, 40(%rdx)         /* EINT */

    /* ---- advance to next cell ---- */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits

/* spark_rkupdate: x86-64, System V ABI, GNU as (AT&T syntax)
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 *   rdi = n
 *   rsi = s0          (6 doubles per cell, input only)
 *   rdx = s           (6 doubles per cell, in/out)
 *   rcx = flux        (5 doubles per face, n+1 faces)
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Only caller-saved registers are used, so nothing needs saving.
 */

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    divsd   %xmm1, %xmm0          /* xmm0 = r = dt / dx */

    xorl    %eax, %eax            /* i = 0 */

.Lcell:
    /* -------- v = 0 : density -------- */
    movsd   (%rsi), %xmm7         /* a0 = s0[6i + DENS] */
    movsd   (%rdx), %xmm8         /* b0 = s[6i + DENS]  */
    movsd   %xmm2, %xmm10
    mulsd   %xmm7, %xmm10         /* c1 * u0[0]  (u0[0] = a0) */
    movsd   %xmm3, %xmm11
    mulsd   %xmm8, %xmm11         /* c2 * us[0]  (us[0] = b0) */
    addsd   %xmm11, %xmm10        /* c1*u0[0] + c2*us[0] */
    movsd   40(%rcx), %xmm11      /* fr[0] */
    subsd   (%rcx), %xmm11        /* df = fr[0] - fl[0] */
    mulsd   %xmm0, %xmm11         /* r * df */
    mulsd   %xmm4, %xmm11         /* c3 * (r * df) */
    subsd   %xmm11, %xmm10        /* u[0] = sum - c3*(r*df)
                                     (== sum + c3*(-(r*df)) bit-exactly) */
    /* rho = u[0] > smalldens ? u[0] : smalldens */
    maxsd   %xmm5, %xmm10         /* dst>src ? dst : src */
    movsd   %xmm10, %xmm9         /* xmm9 = rho (kept for divides) */
    movsd   %xmm10, (%rdx)        /* b[DENS] = rho */

    /* -------- v = 1 : x-velocity -------- */
    movsd   8(%rsi), %xmm10       /* a[VELX] */
    mulsd   %xmm7, %xmm10         /* u0[1] = a0 * a[VELX] */
    movsd   8(%rdx), %xmm11       /* b[VELX] */
    mulsd   %xmm8, %xmm11         /* us[1] = b0 * b[VELX] */
    mulsd   %xmm2, %xmm10         /* c1 * u0[1] */
    mulsd   %xmm3, %xmm11         /* c2 * us[1] */
    addsd   %xmm11, %xmm10
    movsd   48(%rcx), %xmm11      /* fr[1] */
    subsd   8(%rcx), %xmm11       /* fl[1] */
    mulsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11
    subsd   %xmm11, %xmm10        /* u[1] */
    divsd   %xmm9, %xmm10         /* vx = u[1] / rho */
    movsd   %xmm10, 8(%rdx)       /* b[VELX] = vx */
    movaps  %xmm10, %xmm12        /* save vx */

    /* -------- v = 2 : y-velocity -------- */
    movsd   16(%rsi), %xmm10
    mulsd   %xmm7, %xmm10         /* u0[2] */
    movsd   16(%rdx), %xmm11
    mulsd   %xmm8, %xmm11         /* us[2] */
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    movsd   56(%rcx), %xmm11      /* fr[2] */
    subsd   16(%rcx), %xmm11      /* fl[2] */
    mulsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11
    subsd   %xmm11, %xmm10        /* u[2] */
    divsd   %xmm9, %xmm10         /* vy = u[2] / rho */
    movsd   %xmm10, 16(%rdx)      /* b[VELY] = vy */
    movaps  %xmm10, %xmm13        /* save vy */

    /* -------- v = 3 : z-velocity -------- */
    movsd   24(%rsi), %xmm10
    mulsd   %xmm7, %xmm10         /* u0[3] */
    movsd   24(%rdx), %xmm11
    mulsd   %xmm8, %xmm11         /* us[3] */
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    movsd   64(%rcx), %xmm11      /* fr[3] */
    subsd   24(%rcx), %xmm11      /* fl[3] */
    mulsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11
    subsd   %xmm11, %xmm10        /* u[3] */
    divsd   %xmm9, %xmm10         /* vz = u[3] / rho */
    movsd   %xmm10, 24(%rdx)      /* b[VELZ] = vz */
    movaps  %xmm10, %xmm14        /* save vz */

    /* -------- v = 4 : total energy -------- */
    movsd   32(%rsi), %xmm10
    mulsd   %xmm7, %xmm10         /* u0[4] */
    movsd   32(%rdx), %xmm11
    mulsd   %xmm8, %xmm11         /* us[4] */
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    movsd   72(%rcx), %xmm11      /* fr[4] */
    subsd   32(%rcx), %xmm11      /* fl[4] */
    mulsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11
    subsd   %xmm11, %xmm10        /* u[4] */
    divsd   %xmm9, %xmm10         /* e = u[4] / rho */
    /* e = smalle > e ? smalle : e */
    movaps  %xmm6, %xmm11
    maxsd   %xmm10, %xmm11        /* smalle>e ? smalle : e  (= e) */
    movsd   %xmm11, 32(%rdx)      /* b[ENER] = e */

    /* -------- internal energy --------
       ei = e - 0.5 * (vx*vx + vy*vy + vz*vz)   */
    mulsd   %xmm12, %xmm12        /* vx*vx */
    mulsd   %xmm13, %xmm13        /* vy*vy */
    mulsd   %xmm14, %xmm14        /* vz*vz */
    addsd   %xmm13, %xmm12        /* vx^2 + vy^2 */
    addsd   %xmm14, %xmm12        /* ... + vz^2 */
    mulsd   .LChalf(%rip), %xmm12 /* 0.5 * (kinetic energy) */
    subsd   %xmm12, %xmm11        /* ei = e - 0.5*ke */
    /* b[EINT] = smalle > ei ? smalle : ei */
    movaps  %xmm6, %xmm10
    maxsd   %xmm11, %xmm10
    movsd   %xmm10, 40(%rdx)      /* b[EINT] */

    /* -------- next cell -------- */
    addq    $48, %rsi             /* s0   += 6 doubles */
    addq    $48, %rdx             /* s    += 6 doubles */
    addq    $40, %rcx             /* flux += 5 doubles */
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcell

    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

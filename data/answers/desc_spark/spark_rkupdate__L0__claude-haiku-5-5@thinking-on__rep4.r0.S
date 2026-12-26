/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * SysV args: rdi=n, rsi=s0, rdx=s, rcx=flux,
 *            xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3,
 *            xmm5=smalldens, xmm6=smalle
 */

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

    /* COMP v, off, froff, dst
     * Computes u[v] = c1*u0[v] + c2*us[v] + c3*(-(r*(fr[v]-fl[v])))
     * off   = 8*v          (byte offset of v within a cell / left face)
     * froff = 8*v + 40     (byte offset of v within right face)
     * a0 is in xmm15, b0 (current density) is in xmm8.
     * Result is stored in dst.
     * Clobbers xmm1, xmm7.
     */
    .macro COMP v, off, froff, dst
        .if \v == 0
            movapd %xmm15, %xmm7          /* u0[0] = a0 */
        .else
            movsd \off(%rsi), %xmm7       /* a[v] */
            mulsd %xmm15, %xmm7           /* a0*a[v] */
        .endif
        mulsd %xmm2, %xmm7                /* c1*u0[v] */
        .if \v == 0
            movapd %xmm8, %xmm1           /* us[0] = b0 */
        .else
            movsd \off(%rdx), %xmm1       /* b[v] */
            mulsd %xmm8, %xmm1            /* b0*b[v] */
        .endif
        mulsd %xmm3, %xmm1                /* c2*us[v] */
        addsd %xmm1, %xmm7                /* c1*u0[v] + c2*us[v] */
        movsd \froff(%rcx), %xmm1         /* fr[v] */
        subsd \off(%rcx), %xmm1           /* fr[v] - fl[v] */
        mulsd %xmm0, %xmm1                /* r*(fr[v]-fl[v]) */
        xorpd %xmm9, %xmm1                /* -(r*(...)) : sign flip */
        mulsd %xmm4, %xmm1                /* c3*(-(...)) */
        addsd %xmm1, %xmm7                /* u[v] */
        movapd %xmm7, \dst
    .endm

    .p2align 4
spark_rkupdate:
    testq %rdi, %rdi
    jle   .Ldone

    divsd   %xmm1, %xmm0                  /* xmm0 = r = dt/dx */
    pcmpeqd %xmm9, %xmm9
    psllq   $63, %xmm9                    /* xmm9 = sign-bit mask */

    .p2align 4
.Lloop:
    movsd (%rsi), %xmm15                  /* a0 = s0 density */
    movsd (%rdx), %xmm8                   /* b0 = s density  */

    COMP 0, 0,  40, %xmm10                /* U0 */
    COMP 1, 8,  48, %xmm11                /* U1 */
    COMP 2, 16, 56, %xmm12                /* U2 */
    COMP 3, 24, 64, %xmm13                /* U3 */
    COMP 4, 32, 72, %xmm14                /* U4 */

    /* rho = U0 > smalldens ? U0 : smalldens */
    movapd %xmm10, %xmm7
    maxsd  %xmm5, %xmm7                   /* xmm7 = rho */

    /* vx, vy, vz, e */
    movapd %xmm11, %xmm1
    divsd  %xmm7, %xmm1                   /* xmm1 = vx */
    movapd %xmm12, %xmm8
    divsd  %xmm7, %xmm8                   /* xmm8 = vy */
    movapd %xmm13, %xmm15
    divsd  %xmm7, %xmm15                  /* xmm15 = vz */
    movapd %xmm14, %xmm10
    divsd  %xmm7, %xmm10                  /* xmm10 = e (raw) */

    /* e = smalle > e ? smalle : e */
    movapd %xmm6, %xmm11
    maxsd  %xmm10, %xmm11                 /* xmm11 = e (clamped) */

    /* sum = vx*vx + vy*vy + vz*vz */
    movapd %xmm1, %xmm12
    mulsd  %xmm1, %xmm12                  /* vx*vx */
    movapd %xmm8, %xmm13
    mulsd  %xmm8, %xmm13                  /* vy*vy */
    addsd  %xmm13, %xmm12                 /* vx*vx + vy*vy */
    movapd %xmm15, %xmm13
    mulsd  %xmm15, %xmm13                 /* vz*vz */
    addsd  %xmm13, %xmm12                 /* sum */

    /* ei = e - 0.5*sum */
    movq   $0x3FE0000000000000, %rax      /* 0.5 */
    movq   %rax, %xmm14
    mulsd  %xmm14, %xmm12                 /* 0.5*sum */
    movapd %xmm11, %xmm13
    subsd  %xmm12, %xmm13                 /* ei = e - 0.5*sum */

    /* eint = smalle > ei ? smalle : ei */
    movapd %xmm6, %xmm12
    maxsd  %xmm13, %xmm12                 /* xmm12 = eint */

    /* stores: rho, vx, vy, vz, e, eint */
    movsd %xmm7,  0(%rdx)
    movsd %xmm1,  8(%rdx)
    movsd %xmm8, 16(%rdx)
    movsd %xmm15,24(%rdx)
    movsd %xmm11,32(%rdx)
    movsd %xmm12,40(%rdx)

    addq $48, %rsi
    addq $48, %rdx
    addq $40, %rcx
    decq %rdi
    jnz  .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits

/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * SysV AMD64 arguments:
 *   rdi = n
 *   rsi = s0
 *   rdx = s
 *   rcx = flux
 *   xmm0 = dt
 *   xmm1 = dx
 *   xmm2 = c1
 *   xmm3 = c2
 *   xmm4 = c3
 *   xmm5 = smalldens
 *   xmm6 = smalle
 */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    /* r = dt / dx, kept in xmm0 for the whole function */
    divsd   %xmm1, %xmm0

    /* set up the walking pointers */
    movq    %rsi, %rax        /* rax = a  (s0 + 6*i)       */
    movq    %rdx, %r8         /* r8  = b  (s  + 6*i)       */
    movq    %rcx, %r9         /* r9  = fl (flux + 5*i)     */
                               /* fr = r9 + 40 always       */

.Lloop:
    testq   %rdi, %rdi
    jz      .Ldone

    /* ---- component 0 : DENS ---- */
    movsd   (%rax), %xmm7          /* a0 */
    movsd   (%r8),  %xmm8          /* b0 */

    movsd   (%r9),   %xmm11        /* fl0 */
    movsd   40(%r9), %xmm12        /* fr0 */
    subsd   %xmm11, %xmm12         /* diff */
    mulsd   %xmm0,  %xmm12         /* r*diff */
    mulsd   %xmm4,  %xmm12         /* term = c3*r*diff */

    movsd   %xmm7, %xmm14          /* au0 = a0 */
    mulsd   %xmm2, %xmm14          /* c1*au0 */
    movsd   %xmm8, %xmm15          /* bu0 = b0 */
    mulsd   %xmm3, %xmm15          /* c2*bu0 */
    addsd   %xmm15, %xmm14
    subsd   %xmm12, %xmm14         /* u0 */

    /* rho = u0 > smalldens ? u0 : smalldens */
    ucomisd %xmm5, %xmm14
    ja      .Lrho_ok
    movsd   %xmm5, %xmm14
.Lrho_ok:
    movsd   %xmm14, %xmm13         /* xmm13 = rho (kept) */
    movsd   %xmm13, (%r8)          /* b[DENS] = rho */

    /* ---- component 1 : VELX ---- */
    movsd   %xmm7, %xmm14
    mulsd   8(%rax), %xmm14        /* au1 = a0*a1 */
    movsd   %xmm8, %xmm15
    mulsd   8(%r8), %xmm15         /* bu1 = b0*b1 */

    movsd   8(%r9),  %xmm11
    movsd   48(%r9), %xmm12
    subsd   %xmm11, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   %xmm4, %xmm12          /* term1 */

    mulsd   %xmm2, %xmm14
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm12, %xmm14         /* u1 */

    divsd   %xmm13, %xmm14         /* vx */
    movsd   %xmm14, %xmm1          /* keep vx */
    movsd   %xmm1, 8(%r8)

    /* ---- component 2 : VELY ---- */
    movsd   %xmm7, %xmm14
    mulsd   16(%rax), %xmm14
    movsd   %xmm8, %xmm15
    mulsd   16(%r8), %xmm15

    movsd   16(%r9), %xmm11
    movsd   56(%r9), %xmm12
    subsd   %xmm11, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   %xmm4, %xmm12

    mulsd   %xmm2, %xmm14
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm12, %xmm14

    divsd   %xmm13, %xmm14         /* vy */
    movsd   %xmm14, %xmm9          /* keep vy */
    movsd   %xmm9, 16(%r8)

    /* ---- component 3 : VELZ ---- */
    movsd   %xmm7, %xmm14
    mulsd   24(%rax), %xmm14
    movsd   %xmm8, %xmm15
    mulsd   24(%r8), %xmm15

    movsd   24(%r9), %xmm11
    movsd   64(%r9), %xmm12
    subsd   %xmm11, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   %xmm4, %xmm12

    mulsd   %xmm2, %xmm14
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm12, %xmm14

    divsd   %xmm13, %xmm14         /* vz */
    movsd   %xmm14, %xmm10         /* keep vz */
    movsd   %xmm10, 24(%r8)

    /* ---- component 4 : ENER ---- */
    movsd   %xmm7, %xmm14
    mulsd   32(%rax), %xmm14
    movsd   %xmm8, %xmm15
    mulsd   32(%r8), %xmm15

    movsd   32(%r9), %xmm11
    movsd   72(%r9), %xmm12
    subsd   %xmm11, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   %xmm4, %xmm12

    mulsd   %xmm2, %xmm14
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm12, %xmm14         /* u4 */

    divsd   %xmm13, %xmm14         /* e (before clamp) */

    /* e = smalle > e ? smalle : e */
    ucomisd %xmm14, %xmm6
    jna     .Le_ok
    movsd   %xmm6, %xmm14
.Le_ok:
    movsd   %xmm14, 32(%r8)        /* b[ENER] = e */
    movsd   %xmm14, %xmm11         /* keep e for EINT computation */

    /* ei = e - 0.5*(vx*vx + vy*vy + vz*vz) */
    movsd   %xmm1, %xmm12
    mulsd   %xmm1, %xmm12          /* vx*vx */
    movsd   %xmm9, %xmm14
    mulsd   %xmm9, %xmm14          /* vy*vy */
    addsd   %xmm14, %xmm12
    movsd   %xmm10, %xmm14
    mulsd   %xmm10, %xmm14         /* vz*vz */
    addsd   %xmm14, %xmm12

    mulsd   .Lhalf(%rip), %xmm12   /* 0.5 * sum */

    movsd   %xmm11, %xmm14         /* e */
    subsd   %xmm12, %xmm14         /* ei */

    /* ei = smalle > ei ? smalle : ei */
    ucomisd %xmm14, %xmm6
    jna     .Lei_ok
    movsd   %xmm6, %xmm14
.Lei_ok:
    movsd   %xmm14, 40(%r8)        /* b[EINT] = ei */

    /* advance pointers and loop */
    addq    $48, %rax
    addq    $48, %r8
    addq    $40, %r9
    decq    %rdi
    jmp     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, . - spark_rkupdate

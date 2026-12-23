/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * Register use on entry (System V AMD64):
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Scalar SSE2 only. Calls no other function.
 */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text

/* COMP off
 * Computes c1*(rho0*s0[v]) + c2*(rho*s[v]) - k*(flux[right][v] - flux[left][v])
 * into %xmm10, where v*8 == off.
 * Uses %r10 (48*i), %r11 (&flux[5*i]), %xmm8 (rho0), %xmm9 (rho),
 * %xmm0 (k = c3*dt/dx), %xmm2 (c1), %xmm3 (c2).
 * Clobbers %xmm10, %xmm11, %xmm12 only.
 */
    .macro COMP off
    movsd   \off(%rsi,%r10), %xmm10
    mulsd   %xmm8, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   \off(%rdx,%r10), %xmm11
    mulsd   %xmm9, %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    movsd   (\off+40)(%r11), %xmm12
    subsd   \off(%r11), %xmm12
    mulsd   %xmm0, %xmm12
    subsd   %xmm12, %xmm10
    .endm

    .globl spark_rkupdate
    .type  spark_rkupdate, @function
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Lret

    /* k = c3 * (dt / dx) */
    divsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0

    movsd   .Lhalf(%rip), %xmm7     /* 0.5 */
    xorl    %eax, %eax              /* i = 0 */

.Lloop:
    imulq   $48, %rax, %r10         /* byte offset of cell i in s0 and s */
    imulq   $40, %rax, %r11         /* byte offset of flux[5*i] */
    addq    %rcx, %r11              /* r11 = &flux[5*i] (left face of cell i) */

    movsd   (%rsi,%r10), %xmm8      /* rho0 = s0[0] */
    movsd   (%rdx,%r10), %xmm9      /* rho  = s[0]  */

    /* ---- mass ---- */
    movapd  %xmm8, %xmm10
    mulsd   %xmm2, %xmm10           /* c1*rho0 */
    movapd  %xmm9, %xmm11
    mulsd   %xmm3, %xmm11           /* c2*rho */
    addsd   %xmm11, %xmm10
    movsd   40(%r11), %xmm12        /* flux right, mass */
    subsd   (%r11), %xmm12          /* minus flux left, mass */
    mulsd   %xmm0, %xmm12
    subsd   %xmm12, %xmm10
    maxsd   %xmm5, %xmm10           /* rho_new = max(mass, smalldens) */
    movsd   %xmm10, (%rdx,%r10)     /* s[0] = rho_new (old rho already read) */
    movapd  %xmm10, %xmm13          /* keep rho_new in xmm13 */

    xorpd   %xmm14, %xmm14          /* ke = 0 */

    /* ---- x-momentum ---- */
    COMP    8
    divsd   %xmm13, %xmm10
    movsd   %xmm10, 8(%rdx,%r10)    /* s[1] = ux */
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm14

    /* ---- y-momentum ---- */
    COMP    16
    divsd   %xmm13, %xmm10
    movsd   %xmm10, 16(%rdx,%r10)   /* s[2] = uy */
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm14

    /* ---- z-momentum ---- */
    COMP    24
    divsd   %xmm13, %xmm10
    movsd   %xmm10, 24(%rdx,%r10)   /* s[3] = uz */
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm14

    /* ---- total energy ---- */
    COMP    32
    divsd   %xmm13, %xmm10
    maxsd   %xmm6, %xmm10           /* E = max(E/rho, smalle) */
    movsd   %xmm10, 32(%rdx,%r10)   /* s[4] = E */

    /* ---- internal energy: e = max(E - 0.5*|u|^2, smalle) ---- */
    mulsd   %xmm7, %xmm14           /* 0.5*|u|^2 */
    subsd   %xmm14, %xmm10
    maxsd   %xmm6, %xmm10
    movsd   %xmm10, 40(%rdx,%r10)   /* s[5] = e */

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Lret:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits

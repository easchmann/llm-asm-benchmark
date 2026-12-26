/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V AMD64 register assignment on entry:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3 (c)
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Working registers inside the cell loop:
 *   xmm4  = theta = c3*dt (computed once)
 *   xmm8,9,10 = scratch for each component
 *   xmm11 = rho~, xmm12 = m_x~, xmm13 = m_y~, xmm14 = m_z~, xmm15 = E~
 *   xmm7  = rho+, xmm8 = u+x, xmm9 = u+y, xmm10 = u+z, xmm0 = q+
 *
 * Only SSE2 scalar instructions are used; no calls are made.
 */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

/*
 * COMP so, fm, fp, dst
 *   so  : byte offset of state component w inside a cell (0,8,16,24,32)
 *   fm  : byte offset of flux component w of face i   (left face)
 *   fp  : byte offset of flux component w of face i+1 (right face)
 *   dst : register receiving U_w
 *
 * Computes U_w = a*U0_w + b*Us_w - theta*((Fp_w - Fm_w)/dx)
 * where U0_w = rho0*v0_w (or rho0 for w=0) and Us_w = rhos*vs_w (or rhos for w=0).
 */
    .macro COMP so, fm, fp, dst
    .if \so == 0
    movsd 0(%rsi), %xmm8          /* U0_0 = rho0 */
    movsd 0(%rdx), %xmm9          /* Us_0 = rho  */
    .else
    movsd \so(%rsi), %xmm8        /* v0_w */
    mulsd 0(%rsi), %xmm8          /* rho0*v0_w */
    movsd \so(%rdx), %xmm9        /* vs_w */
    mulsd 0(%rdx), %xmm9          /* rhos*vs_w */
    .endif
    mulsd %xmm2, %xmm8            /* a*U0_w */
    mulsd %xmm3, %xmm9            /* b*Us_w */
    addsd %xmm9, %xmm8            /* a*U0_w + b*Us_w */
    movsd \fp(%rcx), %xmm10       /* Fp_w */
    subsd \fm(%rcx), %xmm10       /* Fp_w - Fm_w */
    divsd %xmm1, %xmm10           /* DF_w = (Fp_w - Fm_w)/dx */
    mulsd %xmm4, %xmm10           /* theta*DF_w */
    subsd %xmm10, %xmm8           /* + theta*(-DF_w) */
    movapd %xmm8, \dst
    .endm

spark_rkupdate:
    testq %rdi, %rdi
    jle   .Lret

    mulsd %xmm0, %xmm4            /* xmm4 = theta = c3*dt */

.Lloop:
    /* U~ components: mass, x-mom, y-mom, z-mom, energy */
    COMP 0,  0,  40, %xmm11
    COMP 8,  8,  48, %xmm12
    COMP 16, 16, 56, %xmm13
    COMP 24, 24, 64, %xmm14
    COMP 32, 32, 72, %xmm15

    /* rho+ = max(rho~, smalldens) */
    movapd %xmm11, %xmm7
    maxsd  %xmm5, %xmm7

    /* u+ = m~ / rho+ */
    movapd %xmm12, %xmm8
    divsd  %xmm7, %xmm8
    movapd %xmm13, %xmm9
    divsd  %xmm7, %xmm9
    movapd %xmm14, %xmm10
    divsd  %xmm7, %xmm10

    /* q+ = max(smalle, E~ / rho+) */
    movapd %xmm15, %xmm0
    divsd  %xmm7, %xmm0
    maxsd  %xmm6, %xmm0

    /* k+ = 0.5 * |u+|^2 */
    movapd %xmm8, %xmm11
    mulsd  %xmm8, %xmm11          /* ux^2 */
    movapd %xmm9, %xmm12
    mulsd  %xmm9, %xmm12          /* uy^2 */
    movapd %xmm10, %xmm13
    mulsd  %xmm10, %xmm13         /* uz^2 */
    addsd  %xmm12, %xmm11
    addsd  %xmm13, %xmm11         /* |u|^2 */
    movsd  .Lhalf(%rip), %xmm12
    mulsd  %xmm12, %xmm11         /* k+ */

    /* e+ = max(smalle, q+ - k+) */
    movapd %xmm0, %xmm12
    subsd  %xmm11, %xmm12
    maxsd  %xmm6, %xmm12

    /* store s[i] = (rho+, u+x, u+y, u+z, q+, e+) */
    movsd %xmm7,  0(%rdx)
    movsd %xmm8,  8(%rdx)
    movsd %xmm9,  16(%rdx)
    movsd %xmm10, 24(%rdx)
    movsd %xmm0,  32(%rdx)
    movsd %xmm12, 40(%rdx)

    addq $48, %rsi                /* next cell of s0 */
    addq $48, %rdx                /* next cell of s  */
    addq $40, %rcx                /* next face of flux (5 doubles) */
    decq %rdi
    jnz  .Lloop

.Lret:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits

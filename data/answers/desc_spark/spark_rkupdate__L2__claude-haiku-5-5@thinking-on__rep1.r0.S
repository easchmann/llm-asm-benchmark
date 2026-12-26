/* spark_rkupdate: Runge-Kutta stage update, scalar SSE2, GNU as (AT&T), x86-64 SysV.
 *
 * Arguments:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Per cell i (state stride 48 bytes, flux stride 40 bytes):
 *   U_w = a*U0_w + b*Us_w - theta*((F+_w - F-_w)/dx),  theta = c3*dt
 *   U0_w, Us_w: w=0 -> rho; w=1..4 -> rho*X with X = vx, vy, vz, q at offset 8w
 *   rho+ = max(rho~, smalldens); u+ = m~/rho+; q+ = max(smalle, E~/rho+)
 *   k = 0.5*|u+|^2; e+ = max(smalle, q+ - k)
 *   s[i] <- (rho+, ux, uy, uz, q+, e+)
 *
 * Only caller-saved registers are used, so no stack frame is needed.
 */

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function
    .p2align 4
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* theta = c3 * dt, kept in xmm4 */
    mulsd   %xmm4, %xmm0
    movapd  %xmm0, %xmm4

    movq    %rdi, %r8               /* loop counter */

.Lloop:
    /* ---- w = 0 : mass -> xmm8 ---- */
    movsd   0(%rsi), %xmm8          /* rho0 */
    mulsd   %xmm2, %xmm8            /* a*rho0 */
    movsd   0(%rdx), %xmm13         /* rhos */
    mulsd   %xmm3, %xmm13           /* b*rhos */
    addsd   %xmm13, %xmm8
    movsd   40(%rcx), %xmm7         /* F+_0 */
    subsd   0(%rcx), %xmm7          /* F+_0 - F-_0 */
    divsd   %xmm1, %xmm7            /* DF_0 */
    mulsd   %xmm4, %xmm7            /* theta*DF_0 */
    subsd   %xmm7, %xmm8            /* rho~ */

    /* ---- w = 1 : x-momentum -> xmm9 ---- */
    movsd   0(%rsi), %xmm9          /* rho0 */
    mulsd   8(%rsi), %xmm9          /* rho0*vx0 */
    mulsd   %xmm2, %xmm9            /* a*rho0*vx0 */
    movsd   0(%rdx), %xmm13         /* rhos */
    mulsd   8(%rdx), %xmm13         /* rhos*vxs */
    mulsd   %xmm3, %xmm13           /* b*rhos*vxs */
    addsd   %xmm13, %xmm9
    movsd   48(%rcx), %xmm7
    subsd   8(%rcx), %xmm7
    divsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    subsd   %xmm7, %xmm9            /* mx~ */

    /* ---- w = 2 : y-momentum -> xmm10 ---- */
    movsd   0(%rsi), %xmm10
    mulsd   16(%rsi), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   0(%rdx), %xmm13
    mulsd   16(%rdx), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm10
    movsd   56(%rcx), %xmm7
    subsd   16(%rcx), %xmm7
    divsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    subsd   %xmm7, %xmm10           /* my~ */

    /* ---- w = 3 : z-momentum -> xmm11 ---- */
    movsd   0(%rsi), %xmm11
    mulsd   24(%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   0(%rdx), %xmm13
    mulsd   24(%rdx), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm11
    movsd   64(%rcx), %xmm7
    subsd   24(%rcx), %xmm7
    divsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    subsd   %xmm7, %xmm11           /* mz~ */

    /* ---- w = 4 : energy -> xmm12 ---- */
    movsd   0(%rsi), %xmm12
    mulsd   32(%rsi), %xmm12        /* rho0*q0 */
    mulsd   %xmm2, %xmm12
    movsd   0(%rdx), %xmm13
    mulsd   32(%rdx), %xmm13        /* rhos*qs */
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    movsd   72(%rcx), %xmm7
    subsd   32(%rcx), %xmm7
    divsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    subsd   %xmm7, %xmm12           /* E~ */

    /* ---- rho+ = max(rho~, smalldens) ---- */
    maxsd   %xmm5, %xmm8            /* xmm8 = rho+ */

    /* ---- u+ = m~ / rho+ ---- */
    divsd   %xmm8, %xmm9            /* ux+ */
    divsd   %xmm8, %xmm10           /* uy+ */
    divsd   %xmm8, %xmm11           /* uz+ */

    /* ---- k = 0.5*(ux^2 + uy^2 + uz^2) -> xmm13 ---- */
    movapd  %xmm9, %xmm13
    mulsd   %xmm9, %xmm13
    movapd  %xmm10, %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm11, %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .Lhalf(%rip), %xmm13

    /* ---- q+ = max(E~/rho+, smalle) ---- */
    divsd   %xmm8, %xmm12
    maxsd   %xmm6, %xmm12           /* xmm12 = q+ */

    /* ---- e+ = max(q+ - k, smalle) -> xmm14 ---- */
    movapd  %xmm12, %xmm14
    subsd   %xmm13, %xmm14
    maxsd   %xmm6, %xmm14

    /* ---- store (rho+, ux+, uy+, uz+, q+, e+) into s[i] ---- */
    movsd   %xmm8, 0(%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm14, 40(%rdx)

    /* advance to next cell / face */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    subq    $1, %r8
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits

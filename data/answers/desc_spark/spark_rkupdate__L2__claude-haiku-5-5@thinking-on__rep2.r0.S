/* spark_rkupdate: Runge-Kutta stage update of n cells (x86-64 SysV, GNU as, AT&T).
 *
 * Arguments:
 *   rdi = n
 *   rsi = s0
 *   rdx = s
 *   rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3 (c)
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Register use inside the loop:
 *   rsi = s0 cursor, r8 = s cursor, rcx = flux cursor (face i), rdi = cells left
 *   xmm1 = dx, xmm2 = a, xmm3 = b, xmm5 = rho_min, xmm6 = e_min
 *   xmm7 = theta = c*dt, xmm8 = 0.5
 *   xmm10..xmm15, xmm0, xmm4, xmm9 = temporaries and conservative results
 */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    movapd  %xmm4, %xmm7            /* theta = c3 * dt */
    mulsd   %xmm0, %xmm7
    movsd   .Lhalf(%rip), %xmm8     /* 0.5 */
    movq    %rdx, %r8               /* s cursor */

/* DF macro: xmm10 = theta * ((F+ - F-) / dx) for component at byte offset \off
 * within a 5-double flux record. F- is at \off(%rcx), F+ at (\off+40)(%rcx). */
    .macro DFMUL off
    movsd   (\off+40)(%rcx), %xmm10
    subsd   \off(%rcx), %xmm10
    divsd   %xmm1, %xmm10
    mulsd   %xmm7, %xmm10
    .endm

.Lloop:
    /* ---- mass: rho~ = a*rho0 + b*rhos - theta*DF0 ---- */
    movsd   (%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   (%r8), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    DFMUL   0
    subsd   %xmm10, %xmm11
    movapd  %xmm11, %xmm13          /* rho~ */

    /* ---- x-momentum: a*(rho0*vx0) + b*(rhos*vxs) - theta*DF1 ---- */
    movsd   (%rsi), %xmm11
    mulsd   8(%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   (%r8), %xmm12
    mulsd   8(%r8), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    DFMUL   8
    subsd   %xmm10, %xmm11
    movapd  %xmm11, %xmm14          /* mx~ */

    /* ---- y-momentum ---- */
    movsd   (%rsi), %xmm11
    mulsd   16(%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   (%r8), %xmm12
    mulsd   16(%r8), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    DFMUL   16
    subsd   %xmm10, %xmm11
    movapd  %xmm11, %xmm15          /* my~ */

    /* ---- z-momentum ---- */
    movsd   (%rsi), %xmm11
    mulsd   24(%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   (%r8), %xmm12
    mulsd   24(%r8), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    DFMUL   24
    subsd   %xmm10, %xmm11
    movapd  %xmm11, %xmm9           /* mz~ */

    /* ---- energy: a*(rho0*q0) + b*(rhos*qs) - theta*DF4 ---- */
    movsd   (%rsi), %xmm11
    mulsd   32(%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   (%r8), %xmm12
    mulsd   32(%r8), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    DFMUL   32
    subsd   %xmm10, %xmm11
    movapd  %xmm11, %xmm4           /* E~ */

    /* ---- rho+ = max(rho~, smalldens) ---- */
    maxsd   %xmm5, %xmm13
    movsd   %xmm13, (%r8)

    /* ---- velocities u+ = m~ / rho+ ---- */
    movapd  %xmm14, %xmm11
    divsd   %xmm13, %xmm11          /* ux */
    movsd   %xmm11, 8(%r8)

    movapd  %xmm15, %xmm12
    divsd   %xmm13, %xmm12          /* uy */
    movsd   %xmm12, 16(%r8)

    movapd  %xmm9, %xmm0
    divsd   %xmm13, %xmm0           /* uz */
    movsd   %xmm0, 24(%r8)

    /* ---- q+ = max(e_min, E~ / rho+) ---- */
    divsd   %xmm13, %xmm4
    maxsd   %xmm6, %xmm4
    movsd   %xmm4, 32(%r8)

    /* ---- k+ = 0.5 * (ux^2 + uy^2 + uz^2) ---- */
    movapd  %xmm11, %xmm10
    mulsd   %xmm10, %xmm10
    movapd  %xmm12, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm10
    movapd  %xmm0, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm10
    mulsd   %xmm8, %xmm10           /* k+ */

    /* ---- e+ = max(e_min, q+ - k+) ---- */
    movapd  %xmm4, %xmm11
    subsd   %xmm10, %xmm11
    maxsd   %xmm6, %xmm11
    movsd   %xmm11, 40(%r8)

    /* ---- advance to next cell ---- */
    addq    $48, %rsi
    addq    $48, %r8
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits

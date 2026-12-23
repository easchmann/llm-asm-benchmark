/* call-id: 406471 */
/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * Integer args:  n=%rdi, s0=%rsi, s=%rdx, flux=%rcx
 * SSE args:      dt=%xmm0, dx=%xmm1, c1=%xmm2, c2=%xmm3, c3=%xmm4,
 *                smalldens=%xmm5, smalle=%xmm6
 */

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
    .align  16
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* ---- set up loop-invariant constants ---- */
    mulsd   %xmm0, %xmm4            /* theta = c3*dt            */
    divsd   %xmm1, %xmm4            /* g     = c3*dt/dx         */
    movapd  %xmm4, %xmm9            /* xmm9  = g                */
    movapd  %xmm2, %xmm7            /* xmm7  = a = c1           */
    movapd  %xmm3, %xmm8            /* xmm8  = b = c2           */
    movapd  %xmm5, %xmm10           /* xmm10 = rho_min          */
    movapd  %xmm6, %xmm11           /* xmm11 = e_min            */
    movsd   .LC_half(%rip), %xmm12  /* xmm12 = 0.5              */

    .align  16
.Lloop:
    /* A = a*rho0 , B = b*rho_s */
    movsd   (%rsi), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   (%rdx), %xmm1
    mulsd   %xmm8, %xmm1

    /* rho~ = A + B - g*(F+_m - F-_m) */
    movsd   40(%rcx), %xmm2
    subsd   (%rcx), %xmm2
    mulsd   %xmm9, %xmm2
    movapd  %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    subsd   %xmm2, %xmm4            /* xmm4 = rho~ */

    /* m~_x = A*vx0 + B*vxs - g*(F+_x - F-_x) */
    movsd   8(%rsi), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   8(%rdx), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm5
    movsd   48(%rcx), %xmm2
    subsd   8(%rcx), %xmm2
    mulsd   %xmm9, %xmm2
    subsd   %xmm2, %xmm5            /* xmm5 = m~_x */

    /* m~_y */
    movsd   16(%rsi), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   16(%rdx), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm6
    movsd   56(%rcx), %xmm2
    subsd   16(%rcx), %xmm2
    mulsd   %xmm9, %xmm2
    subsd   %xmm2, %xmm6            /* xmm6 = m~_y */

    /* m~_z */
    movsd   24(%rsi), %xmm13
    mulsd   %xmm0, %xmm13
    movsd   24(%rdx), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm13
    movsd   64(%rcx), %xmm2
    subsd   24(%rcx), %xmm2
    mulsd   %xmm9, %xmm2
    subsd   %xmm2, %xmm13           /* xmm13 = m~_z */

    /* E~ = A*q0 + B*qs - g*(F+_e - F-_e) */
    movsd   32(%rsi), %xmm14
    mulsd   %xmm0, %xmm14
    movsd   32(%rdx), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm14
    movsd   72(%rcx), %xmm2
    subsd   32(%rcx), %xmm2
    mulsd   %xmm9, %xmm2
    subsd   %xmm2, %xmm14           /* xmm14 = E~ */

    /* rho+ = max(rho~, rho_min) */
    maxsd   %xmm10, %xmm4
    movsd   %xmm4, (%rdx)

    /* u+ = m~ / rho+ , q+ = max(e_min, E~/rho+) */
    divsd   %xmm4, %xmm5
    divsd   %xmm4, %xmm6
    divsd   %xmm4, %xmm13
    divsd   %xmm4, %xmm14
    maxsd   %xmm11, %xmm14          /* q+ */

    movsd   %xmm5, 8(%rdx)
    movsd   %xmm6, 16(%rdx)
    movsd   %xmm13, 24(%rdx)
    movsd   %xmm14, 32(%rdx)

    /* k+ = 0.5*|u+|^2 ; e+ = max(e_min, q+ - k+) */
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   %xmm13, %xmm13
    addsd   %xmm6, %xmm5
    addsd   %xmm13, %xmm5
    mulsd   %xmm12, %xmm5
    subsd   %xmm5, %xmm14
    maxsd   %xmm11, %xmm14
    movsd   %xmm14, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata.cst8,"aM",@progbits,8
    .align  8
.LC_half:
    .quad   0x3fe0000000000000      /* 0.5 */

    .section .note.GNU-stack,"",@progbits

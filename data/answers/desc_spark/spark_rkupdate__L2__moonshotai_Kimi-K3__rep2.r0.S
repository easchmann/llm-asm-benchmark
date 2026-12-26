/* spark_rkupdate: one Runge-Kutta stage update, scalar SSE2 version.
 *
 *  SysV AMD64:
 *    rdi = n
 *    rsi = s0        (const double *)
 *    rdx = s         (double *, in/out)
 *    rcx = flux      (const double *)
 *    xmm0 = dt
 *    xmm1 = dx
 *    xmm2 = c1 (a)
 *    xmm3 = c2 (b)
 *    xmm4 = c3 (c)
 *    xmm5 = smalldens
 *    xmm6 = smalle
 */
    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    mulsd   %xmm0, %xmm4            /* xmm4 = theta = c3 * dt */
    movsd   .LC_half(%rip), %xmm7   /* 0.5 for kinetic energy   */

    xorq    %r8, %r8                /* i = 0 */
    .p2align 4
.Lrk_loop:
    /* ---------- component 0: mass ---------- */
    movsd   (%rsi), %xmm8           /* xmm8 = rho0 (kept for u^0 products) */
    movsd   (%rdx), %xmm9           /* xmm9 = rho_s (kept for u^s products) */
    movapd  %xmm8, %xmm10
    mulsd   %xmm2, %xmm10           /* a * rho0            */
    movapd  %xmm9, %xmm15
    mulsd   %xmm3, %xmm15           /* b * rho_s           */
    addsd   %xmm15, %xmm10
    movsd   40(%rcx), %xmm15        /* F+ mass             */
    subsd   (%rcx), %xmm15          /* F+ - F-             */
    divsd   %xmm1, %xmm15           /* DF                  */
    mulsd   %xmm4, %xmm15           /* theta * DF          */
    subsd   %xmm15, %xmm10          /* U0 = a*rho0 + b*rho_s - theta*DF */

    /* ---------- component 1: x-momentum ---------- */
    movsd   8(%rsi), %xmm15
    mulsd   %xmm8, %xmm15           /* rho0 * vx0          */
    mulsd   %xmm2, %xmm15           /* * a                 */
    movsd   8(%rdx), %xmm0
    mulsd   %xmm9, %xmm0
    mulsd   %xmm3, %xmm0            /* b * rho_s * vx_s    */
    addsd   %xmm0, %xmm15
    movsd   48(%rcx), %xmm0         /* F+ x-momentum       */
    subsd   8(%rcx), %xmm0
    divsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm15
    movapd  %xmm15, %xmm11          /* U1                  */

    /* ---------- component 2: y-momentum ---------- */
    movsd   16(%rsi), %xmm15
    mulsd   %xmm8, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   16(%rdx), %xmm0
    mulsd   %xmm9, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm15
    movsd   56(%rcx), %xmm0         /* F+ y-momentum       */
    subsd   16(%rcx), %xmm0
    divsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm15
    movapd  %xmm15, %xmm12          /* U2                  */

    /* ---------- component 3: z-momentum ---------- */
    movsd   24(%rsi), %xmm15
    mulsd   %xmm8, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   24(%rdx), %xmm0
    mulsd   %xmm9, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm15
    movsd   64(%rcx), %xmm0         /* F+ z-momentum       */
    subsd   24(%rcx), %xmm0
    divsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm15
    movapd  %xmm15, %xmm13          /* U3                  */

    /* ---------- component 4: total energy ---------- */
    movsd   32(%rsi), %xmm15
    mulsd   %xmm8, %xmm15           /* rho0 * q0           */
    mulsd   %xmm2, %xmm15
    movsd   32(%rdx), %xmm0
    mulsd   %xmm9, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm15
    movsd   72(%rcx), %xmm0         /* F+ energy           */
    subsd   32(%rcx), %xmm0
    divsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm15
    movapd  %xmm15, %xmm14          /* U4                  */

    /* ---------- primitive variable recovery ---------- */
    maxsd   %xmm5, %xmm10           /* rho+ = max(rho~, smalldens)   */
    divsd   %xmm10, %xmm11          /* vx+ = U1 / rho+               */
    divsd   %xmm10, %xmm12          /* vy+ = U2 / rho+               */
    divsd   %xmm10, %xmm13          /* vz+ = U3 / rho+               */
    divsd   %xmm10, %xmm14          /* E~ / rho+                     */
    maxsd   %xmm6, %xmm14           /* q+ = max(smalle, E~ / rho+)   */

    movapd  %xmm11, %xmm15
    mulsd   %xmm15, %xmm15          /* vx+^2                         */
    movapd  %xmm12, %xmm0
    mulsd   %xmm0, %xmm0            /* vy+^2                         */
    addsd   %xmm0, %xmm15
    movapd  %xmm13, %xmm0
    mulsd   %xmm0, %xmm0            /* vz+^2                         */
    addsd   %xmm0, %xmm15
    mulsd   %xmm7, %xmm15           /* k+ = 0.5 * |u+|^2             */

    movapd  %xmm14, %xmm0
    subsd   %xmm15, %xmm0           /* q+ - k+                       */
    maxsd   %xmm6, %xmm0            /* e+ = max(smalle, q+ - k+)     */

    /* ---------- store updated state ---------- */
    movsd   %xmm10, (%rdx)          /* rho+ */
    movsd   %xmm11, 8(%rdx)         /* vx+  */
    movsd   %xmm12, 16(%rdx)        /* vy+  */
    movsd   %xmm13, 24(%rdx)        /* vz+  */
    movsd   %xmm14, 32(%rdx)        /* q+   */
    movsd   %xmm0, 40(%rdx)         /* e+   */

    addq    $48, %rsi               /* next cell of s0 (6 doubles)  */
    addq    $48, %rdx               /* next cell of s               */
    addq    $40, %rcx               /* next face of flux (5 doubles)*/
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrk_loop

    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

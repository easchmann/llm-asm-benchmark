/* spark_rkupdate
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V ABI argument mapping:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * State cell layout (stride 48 bytes):
 *   +0 density, +8 vx, +16 vy, +24 vz, +32 E (total energy/mass), +40 e
 * Flux face layout (stride 40 bytes, per face):
 *   +0 mass, +8 x-mom, +16 y-mom, +24 z-mom, +32 energy
 *
 * Leaf function: only caller-saved registers are used.
 */

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:

    /* xmm15 = -(dt/dx) */
    divsd   %xmm1, %xmm0            /* dt/dx                 */
    movsd   %xmm0, %xmm15
    xorpd   .LCsign(%rip), %xmm15   /* -(dt/dx)              */

    /* xmm14 = 0.5 */
    movsd   .LChalf(%rip), %xmm14

    mov     %rdi, %r8               /* cell counter = n (n >= 1) */

.Lcell:
    /* ---------------- W[0], rho' ---------------- */
    movsd   (%rsi), %xmm0           /* rho0                  */
    mulsd   %xmm2, %xmm0            /* c1*U0[0]              */
    movsd   (%rdx), %xmm1           /* rho                   */
    mulsd   %xmm3, %xmm1            /* c2*Us[0]              */
    addsd   %xmm1, %xmm0
    movsd   40(%rcx), %xmm1         /* flux[i+1][0]          */
    subsd   (%rcx), %xmm1           /* - flux[i][0]          */
    mulsd   %xmm15, %xmm1           /* * (-(dt/dx))          */
    mulsd   %xmm4, %xmm1            /* * c3                  */
    addsd   %xmm1, %xmm0            /* W[0]                  */
    maxsd   %xmm5, %xmm0            /* rho' = max(W[0], smalldens) */

    /* ---------------- W[1], vx' ---------------- */
    movsd   8(%rsi), %xmm7          /* vx0                   */
    mulsd   (%rsi), %xmm7           /* U0[1] = rho0*vx0      */
    mulsd   %xmm2, %xmm7            /* c1*U0[1]              */
    movsd   8(%rdx), %xmm1          /* vx                    */
    mulsd   (%rdx), %xmm1           /* Us[1] = rho*vx        */
    mulsd   %xmm3, %xmm1            /* c2*Us[1]              */
    addsd   %xmm1, %xmm7
    movsd   48(%rcx), %xmm1
    subsd   8(%rcx), %xmm1
    mulsd   %xmm15, %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm7            /* W[1]                  */
    divsd   %xmm0, %xmm7            /* vx' = W[1]/rho'       */

    /* ---------------- W[2], vy' ---------------- */
    movsd   16(%rsi), %xmm8         /* vy0                   */
    mulsd   (%rsi), %xmm8           /* U0[2] = rho0*vy0      */
    mulsd   %xmm2, %xmm8
    movsd   16(%rdx), %xmm1         /* vy                    */
    mulsd   (%rdx), %xmm1           /* Us[2] = rho*vy        */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm8
    movsd   56(%rcx), %xmm1
    subsd   16(%rcx), %xmm1
    mulsd   %xmm15, %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm8            /* W[2]                  */
    divsd   %xmm0, %xmm8            /* vy' = W[2]/rho'       */

    /* ---------------- W[3], vz' ---------------- */
    movsd   24(%rsi), %xmm9         /* vz0                   */
    mulsd   (%rsi), %xmm9           /* U0[3] = rho0*vz0      */
    mulsd   %xmm2, %xmm9
    movsd   24(%rdx), %xmm1         /* vz                    */
    mulsd   (%rdx), %xmm1           /* Us[3] = rho*vz        */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm9
    movsd   64(%rcx), %xmm1
    subsd   24(%rcx), %xmm1
    mulsd   %xmm15, %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm9            /* W[3]                  */
    divsd   %xmm0, %xmm9            /* vz' = W[3]/rho'       */

    /* ---------------- W[4], E' ---------------- */
    movsd   32(%rsi), %xmm10        /* E0                    */
    mulsd   (%rsi), %xmm10          /* U0[4] = rho0*E0       */
    mulsd   %xmm2, %xmm10
    movsd   32(%rdx), %xmm1         /* E                     */
    mulsd   (%rdx), %xmm1           /* Us[4] = rho*E         */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm10
    movsd   72(%rcx), %xmm1
    subsd   32(%rcx), %xmm1
    mulsd   %xmm15, %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm10           /* W[4]                  */
    divsd   %xmm0, %xmm10           /* W[4]/rho'             */
    maxsd   %xmm6, %xmm10           /* E' = max(W[4]/rho', smalle) */

    /* ---------------- e' ---------------- */
    movsd   %xmm7, %xmm11
    mulsd   %xmm7, %xmm11           /* vx'^2                 */
    movsd   %xmm8, %xmm12
    mulsd   %xmm8, %xmm12           /* vy'^2                 */
    movsd   %xmm9, %xmm13
    mulsd   %xmm9, %xmm13           /* vz'^2                 */
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11          /* vx'^2+vy'^2+vz'^2     */
    mulsd   %xmm14, %xmm11          /* 0.5*(...)             */
    movsd   %xmm10, %xmm12
    subsd   %xmm11, %xmm12          /* E' - 0.5*(...)        */
    maxsd   %xmm6, %xmm12           /* e' = max(..., smalle) */

    /* ---------------- store updated state ---------------- */
    movsd   %xmm0,  (%rdx)          /* rho'                  */
    movsd   %xmm7,  8(%rdx)         /* vx'                   */
    movsd   %xmm8,  16(%rdx)        /* vy'                   */
    movsd   %xmm9,  24(%rdx)        /* vz'                   */
    movsd   %xmm10, 32(%rdx)        /* E'                    */
    movsd   %xmm12, 40(%rdx)        /* e'                    */

    add     $48, %rsi               /* next s0 cell          */
    add     $48, %rdx               /* next s cell           */
    add     $40, %rcx               /* next left face        */
    dec     %r8
    jnz     .Lcell

    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 4
.LCsign:
    .quad   0x8000000000000000      /* sign-bit mask for xorpd negation */
    .quad   0
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

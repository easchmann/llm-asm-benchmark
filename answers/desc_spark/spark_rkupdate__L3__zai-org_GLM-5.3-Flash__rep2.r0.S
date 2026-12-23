/*
 * spark_rkupdate: one stage of a Runge-Kutta update on a 1-D array of cells.
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * State: 6 doubles per cell: density, vx, vy, vz, total e/mass, internal e/mass.
 * Flux:  5 doubles per face (mass, mx, my, mz, energy), faces 0..n.
 *
 * System V AMD64 ABI:
 *   rdi=n  rsi=s0  rdx=s  rcx=flux
 *   xmm0=dt xmm1=dx xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle
 *
 * Register usage in the loop (all caller-saved, no calls made):
 *   xmm2 = c1                       (constant)
 *   xmm3 = c2                       (constant)
 *   xmm4 = c3*dt/dx                 (constant, precomputed)
 *   xmm5 = smalldens                (constant)
 *   xmm6 = smalle                   (constant)
 *   xmm7 = 0.5                      (constant)
 *   xmm0 = rho0 (raw from s0), kept for products
 *   xmm1 = rho  (raw from s),  kept for products
 *   xmm8..xmm12 = new mass, mx, my, mz, E (conserved combinations)
 *   xmm13, xmm14 = temporaries
 */

    .text
    .p2align 4
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    /* k = c3 * dt / dx  (xmm4 = c3 on entry) */
    mulsd   xmm4, xmm0
    divsd   xmm4, xmm1

    /* half = 0.5 built without any memory constant:
       xmm7 = 1.0, xmm0 = 2.0 (dt is already consumed), xmm7 = 1/2 */
    mov     eax, 1
    cvtsi2sd xmm7, eax
    mov     eax, 2
    cvtsi2sd xmm0, eax
    divsd   xmm7, xmm0

    /* r10 walks the flux array: points at the left face of the current cell */
    mov     r10, rcx

    .p2align 4
.Lloop:
    /* Keep raw densities for the momentum/energy products */
    movsd   xmm0, [rsi]                 /* xmm0 = rho0 */
    movsd   xmm1, [rdx]                 /* xmm1 = rho  */

    /* ---- mass: c1*rho0 + c2*rho - k*(fR - fL) ---- */
    movsd   xmm8, xmm0
    mulsd   xmm8, xmm2
    movsd   xmm13, xmm1
    mulsd   xmm13, xmm3
    addsd   xmm8, xmm13
    movsd   xmm13, [r10+40]
    subsd   xmm13, [r10]
    mulsd   xmm13, xmm4
    subsd   xmm8, xmm13

    /* ---- x-momentum: c1*rho0*u0 + c2*rho*u - k*(fR1 - fL1) ---- */
    movsd   xmm9, [rsi+8]
    mulsd   xmm9, xmm0
    movsd   xmm13, [rdx+8]
    mulsd   xmm13, xmm1
    mulsd   xmm9, xmm2
    mulsd   xmm13, xmm3
    addsd   xmm9, xmm13
    movsd   xmm13, [r10+48]
    subsd   xmm13, [r10+8]
    mulsd   xmm13, xmm4
    subsd   xmm9, xmm13

    /* ---- y-momentum ---- */
    movsd   xmm10, [rsi+16]
    mulsd   xmm10, xmm0
    movsd   xmm13, [rdx+16]
    mulsd   xmm13, xmm1
    mulsd   xmm10, xmm2
    mulsd   xmm13, xmm3
    addsd   xmm10, xmm13
    movsd   xmm13, [r10+56]
    subsd   xmm13, [r10+16]
    mulsd   xmm13, xmm4
    subsd   xmm10, xmm13

    /* ---- z-momentum ---- */
    movsd   xmm11, [rsi+24]
    mulsd   xmm11, xmm0
    movsd   xmm13, [rdx+24]
    mulsd   xmm13, xmm1
    mulsd   xmm11, xmm2
    mulsd   xmm13, xmm3
    addsd   xmm11, xmm13
    movsd   xmm13, [r10+64]
    subsd   xmm13, [r10+24]
    mulsd   xmm13, xmm4
    subsd   xmm11, xmm13

    /* ---- energy: c1*rho0*E0 + c2*rho*E - k*(fR4 - fL4) ---- */
    movsd   xmm12, [rsi+32]
    mulsd   xmm12, xmm0
    movsd   xmm13, [rdx+32]
    mulsd   xmm13, xmm1
    mulsd   xmm12, xmm2
    mulsd   xmm13, xmm3
    addsd   xmm12, xmm13
    movsd   xmm13, [r10+72]
    subsd   xmm13, [r10+32]
    mulsd   xmm13, xmm4
    subsd   xmm12, xmm13

    /* ---- new density, floored at smalldens ---- */
    maxsd   xmm8, xmm5

    /* ---- new velocities = momenta / new density ---- */
    divsd   xmm9, xmm8
    divsd   xmm10, xmm8
    divsd   xmm11, xmm8

    /* ---- new total energy per mass = energy / new density, floored at smalle ---- */
    divsd   xmm12, xmm8
    maxsd   xmm12, xmm6

    /* ---- new internal energy = E_total - 0.5*(u^2+v^2+w^2), floored at smalle ---- */
    movsd   xmm13, xmm9
    mulsd   xmm13, xmm9
    movsd   xmm14, xmm10
    mulsd   xmm14, xmm10
    addsd   xmm13, xmm14
    movsd   xmm14, xmm11
    mulsd   xmm14, xmm11
    addsd   xmm13, xmm14
    mulsd   xmm13, xmm7
    subsd   xmm12, xmm13
    maxsd   xmm12, xmm6

    /* ---- store updated cell (density, vx, vy, vz, E, e) ---- */
    movsd   [rdx], xmm8
    movsd   [rdx+8], xmm9
    movsd   [rdx+16], xmm10
    movsd   [rdx+24], xmm11
    movsd   [rdx+32], xmm12
    movsd   [rdx+40], xmm12

    /* ---- advance pointers: s0/s by 6 doubles, flux by one face (5 doubles) ---- */
    add     rsi, 48
    add     rdx, 48
    add     r10, 40
    dec     rdi
    jnz     .Lloop

    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits

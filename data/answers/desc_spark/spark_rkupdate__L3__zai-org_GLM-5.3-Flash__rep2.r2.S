/*
 * spark_rkupdate: one stage of a Runge-Kutta update on a 1-D array of cells.
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V AMD64 ABI:
 *   %rdi = n   %rsi = s0   %rdx = s   %rcx = flux
 *   %xmm0 = dt  %xmm1 = dx  %xmm2 = c1  %xmm3 = c2  %xmm4 = c3
 *   %xmm5 = smalldens  %xmm6 = smalle
 *
 * Fixed registers inside the loop:
 *   %xmm2 = c1
 *   %xmm3 = c2
 *   %xmm4 = c3 * dt / dx
 *   %xmm5 = smalldens
 *   %xmm6 = smalle
 *   %xmm7 = 0.5
 *   %xmm0 = rho0 (density from s0), %xmm1 = rho (density from s)
 *   %xmm8..%xmm12 = new mass, x, y, z momentum, total energy
 *   %xmm13, %xmm14 = temporaries
 *   %r10 = current face pointer into flux
 *   %rsi, %rdx walk s0 and s (6 doubles per cell)
 */

    .text
    .p2align 4
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    /* k = c3 * dt / dx  (dt consumed -> %xmm0 is free) */
    mulsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm4

    /* build 0.5 without a memory constant */
    movl    $1, %eax
    cvtsi2sd %eax, %xmm7
    movl    $2, %eax
    cvtsi2sd %eax, %xmm0
    divsd   %xmm0, %xmm7

    /* face pointer starts at the left face of cell 0 */
    mov     %rcx, %r10

    .p2align 4
.Lloop:
    /* raw densities, kept for the products with velocities/energies */
    movsd   (%rsi), %xmm0
    movsd   (%rdx), %xmm1

    /* mass: c1*rho0 + c2*rho - k*(fR - fL) */
    movsd   %xmm0, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm1, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm8
    movsd   40(%r10), %xmm13
    subsd   0(%r10), %xmm13
    mulsd   %xmm4, %xmm13
    subsd   %xmm13, %xmm8

    /* x-momentum: c1*rho0*u0 + c2*rho*u - k*(fR1 - fL1) */
    movsd   8(%rsi), %xmm9
    mulsd   %xmm0, %xmm9
    movsd   8(%rdx), %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm9
    movsd   48(%r10), %xmm13
    subsd   8(%r10), %xmm13
    mulsd   %xmm4, %xmm13
    subsd   %xmm13, %xmm9

    /* y-momentum */
    movsd   16(%rsi), %xmm10
    mulsd   %xmm0, %xmm10
    movsd   16(%rdx), %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm10
    movsd   56(%r10), %xmm13
    subsd   16(%r10), %xmm13
    mulsd   %xmm4, %xmm13
    subsd   %xmm13, %xmm10

    /* z-momentum */
    movsd   24(%rsi), %xmm11
    mulsd   %xmm0, %xmm11
    movsd   24(%rdx), %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm2, %xmm11
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm11
    movsd   64(%r10), %xmm13
    subsd   24(%r10), %xmm13
    mulsd   %xmm4, %xmm13
    subsd   %xmm13, %xmm11

    /* energy: c1*rho0*E0 + c2*rho*E - k*(fR4 - fL4) */
    movsd   32(%rsi), %xmm12
    mulsd   %xmm0, %xmm12
    movsd   32(%rdx), %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm2, %xmm12
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    movsd   72(%r10), %xmm13
    subsd   32(%r10), %xmm13
    mulsd   %xmm4, %xmm13
    subsd   %xmm13, %xmm12

    /* new density, floored at smalldens */
    maxsd   %xmm5, %xmm8

    /* new velocities = momenta / new density */
    divsd   %xmm8, %xmm9
    divsd   %xmm8, %xmm10
    divsd   %xmm8, %xmm11

    /* new total energy per mass = energy / new density, floored at smalle */
    divsd   %xmm8, %xmm12
    maxsd   %xmm6, %xmm12

    /*
     * new internal energy = new total energy - 0.5*(ux^2+uy^2+uz^2),
     * floored at smalle.  Keep the total energy intact in %xmm12;
     * compute the internal energy in %xmm14.
     */
    movsd   %xmm9, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm10, %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm11, %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm7, %xmm13
    movsd   %xmm12, %xmm14
    subsd   %xmm13, %xmm14
    maxsd   %xmm6, %xmm14

    /* store the six updated values of cell i */
    movsd   %xmm8, 0(%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm14, 40(%rdx)

    /* advance: s0/s by 6 doubles, flux by one face (5 doubles) */
    add     $48, %rsi
    add     $48, %rdx
    add     $40, %r10
    sub     $1, %rdi
    jnz     .Lloop

    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits

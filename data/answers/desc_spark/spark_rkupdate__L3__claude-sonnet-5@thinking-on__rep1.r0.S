/* call-id: 758218 */
        .section .rodata
        .align 8
half_const:
        .double 0.5

        .text
        .globl spark_rkupdate
        .type spark_rkupdate,@function

/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
 * FP args:      xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3,
 *               xmm5=smalldens, xmm6=smalle
 */
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        /* persistent constants */
        movapd  %xmm5, %xmm13          /* smalldens */
        movapd  %xmm6, %xmm14          /* smalle */

        movapd  %xmm4, %xmm15          /* c3 */
        mulsd   %xmm0, %xmm15          /* c3*dt */
        divsd   %xmm1, %xmm15          /* factor = c3*dt/dx */

        /* xmm2 = c1, xmm3 = c2 remain as-is */

.Lloop:
        /* load s0 cell: density0, vx0, vy0, vz0, e0 */
        movsd   (%rsi), %xmm4          /* density0 */
        movsd   8(%rsi), %xmm5         /* vx0 */
        movsd   16(%rsi), %xmm6        /* vy0 */
        movsd   24(%rsi), %xmm7        /* vz0 */
        movsd   32(%rsi), %xmm8        /* e0 */

        mulsd   %xmm4, %xmm5           /* momx0 */
        mulsd   %xmm4, %xmm6           /* momy0 */
        mulsd   %xmm4, %xmm7           /* momz0 */
        mulsd   %xmm4, %xmm8           /* energy0 */
        /* xmm4 = mass0 */

        mulsd   %xmm2, %xmm4           /* c1*mass0 */
        mulsd   %xmm2, %xmm5           /* c1*momx0 */
        mulsd   %xmm2, %xmm6           /* c1*momy0 */
        mulsd   %xmm2, %xmm7           /* c1*momz0 */
        mulsd   %xmm2, %xmm8           /* c1*energy0 */

        /* load s cell: density1, vx1, vy1, vz1, e1 */
        movsd   (%rdx), %xmm9          /* density1 */
        movsd   8(%rdx), %xmm10        /* vx1 */
        movsd   16(%rdx), %xmm11       /* vy1 */
        movsd   24(%rdx), %xmm12       /* vz1 */
        movsd   32(%rdx), %xmm0        /* e1 */

        mulsd   %xmm9, %xmm10          /* momx1 */
        mulsd   %xmm9, %xmm11          /* momy1 */
        mulsd   %xmm9, %xmm12          /* momz1 */
        mulsd   %xmm9, %xmm0           /* energy1 */
        /* xmm9 = mass1 */

        mulsd   %xmm3, %xmm9           /* c2*mass1 */
        mulsd   %xmm3, %xmm10          /* c2*momx1 */
        mulsd   %xmm3, %xmm11          /* c2*momy1 */
        mulsd   %xmm3, %xmm12          /* c2*momz1 */
        mulsd   %xmm3, %xmm0           /* c2*energy1 */

        addsd   %xmm9, %xmm4           /* combined mass (pre-flux) */
        addsd   %xmm10, %xmm5          /* combined momx */
        addsd   %xmm11, %xmm6          /* combined momy */
        addsd   %xmm12, %xmm7          /* combined momz */
        addsd   %xmm0, %xmm8           /* combined energy */

        /* flux difference: right face (rcx+40) minus left face (rcx) */
        movsd   40(%rcx), %xmm9
        subsd   (%rcx), %xmm9
        mulsd   %xmm15, %xmm9
        subsd   %xmm9, %xmm4           /* mass -= factor*diff */

        movsd   48(%rcx), %xmm10
        subsd   8(%rcx), %xmm10
        mulsd   %xmm15, %xmm10
        subsd   %xmm10, %xmm5

        movsd   56(%rcx), %xmm11
        subsd   16(%rcx), %xmm11
        mulsd   %xmm15, %xmm11
        subsd   %xmm11, %xmm6

        movsd   64(%rcx), %xmm12
        subsd   24(%rcx), %xmm12
        mulsd   %xmm15, %xmm12
        subsd   %xmm12, %xmm7

        movsd   72(%rcx), %xmm0
        subsd   32(%rcx), %xmm0
        mulsd   %xmm15, %xmm0
        subsd   %xmm0, %xmm8

        /* xmm4=mass, xmm5=momx, xmm6=momy, xmm7=momz, xmm8=energy */

        maxsd   %xmm13, %xmm4          /* new_density = max(mass, smalldens) */

        divsd   %xmm4, %xmm5           /* new_vx */
        divsd   %xmm4, %xmm6           /* new_vy */
        divsd   %xmm4, %xmm7           /* new_vz */

        divsd   %xmm4, %xmm8           /* energy/new_density */
        maxsd   %xmm14, %xmm8          /* new_e */

        movsd   %xmm5, %xmm9
        mulsd   %xmm5, %xmm9           /* vx^2 */
        movsd   %xmm6, %xmm10
        mulsd   %xmm6, %xmm10          /* vy^2 */
        addsd   %xmm10, %xmm9
        movsd   %xmm7, %xmm10
        mulsd   %xmm7, %xmm10          /* vz^2 */
        addsd   %xmm10, %xmm9          /* sum of squares */
        mulsd   half_const(%rip), %xmm9 /* 0.5 * sum */

        movsd   %xmm8, %xmm10
        subsd   %xmm9, %xmm10          /* new_e - 0.5*v^2 */
        maxsd   %xmm14, %xmm10         /* new_ie */

        movsd   %xmm4, (%rdx)
        movsd   %xmm5, 8(%rdx)
        movsd   %xmm6, 16(%rdx)
        movsd   %xmm7, 24(%rdx)
        movsd   %xmm8, 32(%rdx)
        movsd   %xmm10, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret

        .size spark_rkupdate, .-spark_rkupdate

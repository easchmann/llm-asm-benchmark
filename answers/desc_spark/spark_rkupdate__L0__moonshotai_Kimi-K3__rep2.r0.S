    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
spark_rkupdate:
    divsd   %xmm1, %xmm0          # xmm0 = r = dt / dx
    movsd   .LChalf(%rip), %xmm1  # xmm1 = 0.5

.Lcell:
    movsd   (%rsi), %xmm13        # a0 = s0 density of cell
    movsd   (%rdx), %xmm14        # b0 = s  density of cell

    /* v = 0 (mass): u[0] = c1*a0 + c2*b0 - c3*(r*(fr[0]-fl[0])) */
    movapd  %xmm13, %xmm7
    mulsd   %xmm2, %xmm7
    movapd  %xmm14, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    movsd   40(%rcx), %xmm8
    subsd   (%rcx), %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm7          # u[0]

    /* v = 1 (x-momentum) */
    movsd   8(%rsi), %xmm9
    mulsd   %xmm13, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   8(%rdx), %xmm8
    mulsd   %xmm14, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm9
    movsd   48(%rcx), %xmm8
    subsd   8(%rcx), %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm9          # u[1]

    /* v = 2 (y-momentum) */
    movsd   16(%rsi), %xmm10
    mulsd   %xmm13, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   16(%rdx), %xmm8
    mulsd   %xmm14, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm10
    movsd   56(%rcx), %xmm8
    subsd   16(%rcx), %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm10         # u[2]

    /* v = 3 (z-momentum) */
    movsd   24(%rsi), %xmm11
    mulsd   %xmm13, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   24(%rdx), %xmm8
    mulsd   %xmm14, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm11
    movsd   64(%rcx), %xmm8
    subsd   24(%rcx), %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm11         # u[3]

    /* v = 4 (energy) */
    movsd   32(%rsi), %xmm12
    mulsd   %xmm13, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   32(%rdx), %xmm8
    mulsd   %xmm14, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm12
    movsd   72(%rcx), %xmm8
    subsd   32(%rcx), %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm12         # u[4]

    maxsd   %xmm5, %xmm7          # rho = max(u[0], smalldens)

    divsd   %xmm7, %xmm9          # vx = u[1] / rho
    divsd   %xmm7, %xmm10         # vy = u[2] / rho
    divsd   %xmm7, %xmm11         # vz = u[3] / rho

    movapd  %xmm12, %xmm13
    divsd   %xmm7, %xmm13         # e0 = u[4] / rho
    maxsd   %xmm6, %xmm13         # e  = max(e0, smalle)

    /* ei = e - 0.5 * (vx*vx + vy*vy + vz*vz) */
    movsd   %xmm9, %xmm8
    mulsd   %xmm9, %xmm8          # vx*vx
    movsd   %xmm10, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm8         # + vy*vy
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12
    addsd   %xmm12, %xmm8         # + vz*vz
    mulsd   %xmm1, %xmm8          # * 0.5
    movsd   %xmm13, %xmm12
    subsd   %xmm8, %xmm12         # ei
    maxsd   %xmm6, %xmm12         # eint = max(ei, smalle)

    movsd   %xmm7,  (%rdx)        # b[DENS]
    movsd   %xmm9,  8(%rdx)       # b[VELX]
    movsd   %xmm10, 16(%rdx)      # b[VELY]
    movsd   %xmm11, 24(%rdx)      # b[VELZ]
    movsd   %xmm13, 32(%rdx)      # b[ENER]
    movsd   %xmm12, 40(%rdx)      # b[EINT]

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lcell
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi = n, rsi = s0, rdx = s, rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
# xmm5 = smalldens, xmm6 = smalle

        .text

# Compute u[v] for v >= 1 into \dst.
# xmm7 = a[DENS], xmm8 = b[DENS], xmm0 = r
.macro COMP aoff, foff, dst
        movsd   \aoff(%rsi), \dst
        mulsd   %xmm7, \dst             # a[DENS]*a[v]
        mulsd   %xmm2, \dst             # c1*u0
        movsd   \aoff(%rdx), %xmm9
        mulsd   %xmm8, %xmm9            # b[DENS]*b[v]
        mulsd   %xmm3, %xmm9            # c2*us
        addsd   %xmm9, \dst             # c1*u0 + c2*us
        movsd   40+\foff(%rcx), %xmm9
        subsd   \foff(%rcx), %xmm9      # fr - fl
        mulsd   %xmm0, %xmm9            # r*(fr-fl)
        mulsd   %xmm4, %xmm9            # c3*(r*(fr-fl))
        subsd   %xmm9, \dst
.endm

        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        divsd   %xmm1, %xmm0            # r = dt / dx
        movsd   .Lhalf(%rip), %xmm15
        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        movsd   (%rsi), %xmm7           # a[DENS]
        movsd   (%rdx), %xmm8           # b[DENS]

        # u[0]
        movapd  %xmm7, %xmm10
        mulsd   %xmm2, %xmm10           # c1*u0
        movapd  %xmm8, %xmm9
        mulsd   %xmm3, %xmm9            # c2*us
        addsd   %xmm9, %xmm10
        movsd   40(%rcx), %xmm9
        subsd   (%rcx), %xmm9
        mulsd   %xmm0, %xmm9
        mulsd   %xmm4, %xmm9
        subsd   %xmm9, %xmm10

        COMP    8, 8, %xmm11
        COMP    16, 16, %xmm12
        COMP    24, 24, %xmm13
        COMP    32, 32, %xmm14

        # rho = u0 > smalldens ? u0 : smalldens
        maxsd   %xmm5, %xmm10

        divsd   %xmm10, %xmm11          # vx
        divsd   %xmm10, %xmm12          # vy
        divsd   %xmm10, %xmm13          # vz
        divsd   %xmm10, %xmm14          # e

        # e = smalle > e ? smalle : e
        movapd  %xmm6, %xmm9
        maxsd   %xmm14, %xmm9

        # ke = 0.5*((vx*vx + vy*vy) + vz*vz)
        movapd  %xmm11, %xmm14
        mulsd   %xmm11, %xmm14
        movapd  %xmm12, %xmm1
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm14
        movapd  %xmm13, %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm14
        mulsd   %xmm15, %xmm14

        # ei = e - ke
        movapd  %xmm9, %xmm7
        subsd   %xmm14, %xmm7
        # eint = smalle > ei ? smalle : ei
        movapd  %xmm6, %xmm8
        maxsd   %xmm7, %xmm8

        movsd   %xmm10, (%rdx)
        movsd   %xmm11, 8(%rdx)
        movsd   %xmm12, 16(%rdx)
        movsd   %xmm13, 24(%rdx)
        movsd   %xmm9, 32(%rdx)
        movsd   %xmm8, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits

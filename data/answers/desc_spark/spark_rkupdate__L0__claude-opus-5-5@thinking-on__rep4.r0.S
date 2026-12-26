# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Arguments:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

# Computes u[v] = (c1*u0[v] + c2*us[v]) - c3*(r*(fr[v]-fl[v])) into \out.
# For v >= 1, u0[v] = a0*a[v] and us[v] = b0*b[v].
.macro COMP v, out
        movsd   8*\v(%rsi), \out
        mulsd   %xmm8, \out              # a0 * a[v]
        mulsd   %xmm2, \out              # c1 * u0[v]
        movsd   8*\v(%rdx), %xmm7
        mulsd   %xmm9, %xmm7             # b0 * b[v]
        mulsd   %xmm3, %xmm7             # c2 * us[v]
        addsd   %xmm7, \out
        movsd   40+8*\v(%rcx), %xmm7     # fr[v]
        subsd   8*\v(%rcx), %xmm7        # fr[v] - fl[v]
        mulsd   %xmm0, %xmm7             # r * (...)
        mulsd   %xmm4, %xmm7             # c3 * (...)
        subsd   %xmm7, \out
.endm

spark_rkupdate:
        divsd   %xmm1, %xmm0             # xmm0 = r = dt / dx
        movsd   .Lhalf(%rip), %xmm1      # xmm1 = 0.5
        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        movsd   (%rsi), %xmm8            # a0 = s0 density
        movsd   (%rdx), %xmm9            # b0 = s density

        # u0 = c1*a0 + c2*b0 - c3*(r*(fr0 - fl0))
        movapd  %xmm8, %xmm10
        mulsd   %xmm2, %xmm10
        movapd  %xmm9, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm10
        movsd   40(%rcx), %xmm7
        subsd   (%rcx), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm4, %xmm7
        subsd   %xmm7, %xmm10

        COMP    1, %xmm11
        COMP    2, %xmm12
        COMP    3, %xmm13
        COMP    4, %xmm14

        # rho = u0 > smalldens ? u0 : smalldens
        maxsd   %xmm5, %xmm10

        # velocities and specific total energy
        divsd   %xmm10, %xmm11           # vx
        divsd   %xmm10, %xmm12           # vy
        divsd   %xmm10, %xmm13           # vz
        divsd   %xmm10, %xmm14           # e = u4 / rho

        # e = smalle > e ? smalle : e
        movapd  %xmm6, %xmm7
        maxsd   %xmm14, %xmm7            # xmm7 = e

        # kinetic part: 0.5 * ((vx*vx + vy*vy) + vz*vz)
        movapd  %xmm11, %xmm8
        mulsd   %xmm11, %xmm8
        movapd  %xmm12, %xmm9
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm13, %xmm9
        mulsd   %xmm13, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm1, %xmm8

        # ei = e - kinetic part
        movapd  %xmm7, %xmm15
        subsd   %xmm8, %xmm15

        # eint = smalle > ei ? smalle : ei
        movapd  %xmm6, %xmm9
        maxsd   %xmm15, %xmm9

        # store results
        movsd   %xmm10, (%rdx)
        movsd   %xmm11, 8(%rdx)
        movsd   %xmm12, 16(%rdx)
        movsd   %xmm13, 24(%rdx)
        movsd   %xmm7, 32(%rdx)
        movsd   %xmm9, 40(%rdx)

        # advance to next cell
        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits

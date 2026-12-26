# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Arguments (System V):
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#
# Each cell has 6 doubles (48 bytes); each face has 5 fluxes (40 bytes).
# The loop is scalar and uses no FMA, so rounding matches the plain expression.

        .section .rodata
        .align 16
.Lsignmask:
        .quad 0x8000000000000000, 0
.Lhalf:
        .double 0.5

        .text

# Computes one conserved component into \dst:
#   c1*(rho0*s0[so]) + c2*(rho*s[so]) + c3*(r*(flux[f+1][fo] - flux[f][fo]))
.macro COMP so, fo, dst
        movsd   \so(%rsi), \dst
        mulsd   %xmm9, \dst             # rho0 * q0
        mulsd   %xmm2, \dst             # c1 * U0
        movsd   \so(%rdx), %xmm13
        mulsd   %xmm10, %xmm13          # rho * q
        mulsd   %xmm3, %xmm13           # c2 * Us
        addsd   %xmm13, \dst
        movsd   \fo+40(%rcx), %xmm13
        subsd   \fo(%rcx), %xmm13       # fR - fL
        mulsd   %xmm7, %xmm13           # r * (fR - fL)
        mulsd   %xmm4, %xmm13           # c3 * (...)
        addsd   %xmm13, \dst
.endm

        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        # xmm7 = r = -(dt/dx)
        movapd  %xmm0, %xmm7
        divsd   %xmm1, %xmm7
        xorpd   .Lsignmask(%rip), %xmm7
        # xmm8 = 0.5
        movsd   .Lhalf(%rip), %xmm8

.Lloop:
        movsd   (%rsi), %xmm9           # rho0
        movsd   (%rdx), %xmm10          # rho

        # W0, the density component
        movapd  %xmm9, %xmm11
        mulsd   %xmm2, %xmm11           # c1*rho0
        movapd  %xmm10, %xmm12
        mulsd   %xmm3, %xmm12           # c2*rho
        addsd   %xmm12, %xmm11
        movsd   40(%rcx), %xmm13
        subsd   (%rcx), %xmm13
        mulsd   %xmm7, %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm11
        maxsd   %xmm5, %xmm11           # rho' = W0 > smalldens ? W0 : smalldens
        movsd   %xmm11, (%rdx)

        # vx'
        COMP    8, 8, %xmm14
        divsd   %xmm11, %xmm14
        movsd   %xmm14, 8(%rdx)
        movapd  %xmm14, %xmm15
        mulsd   %xmm14, %xmm15          # ke = vx^2

        # vy'
        COMP    16, 16, %xmm14
        divsd   %xmm11, %xmm14
        movsd   %xmm14, 16(%rdx)
        mulsd   %xmm14, %xmm14
        addsd   %xmm14, %xmm15          # ke += vy^2

        # vz'
        COMP    24, 24, %xmm14
        divsd   %xmm11, %xmm14
        movsd   %xmm14, 24(%rdx)
        mulsd   %xmm14, %xmm14
        addsd   %xmm14, %xmm15          # ke += vz^2

        # E'
        COMP    32, 32, %xmm14
        divsd   %xmm11, %xmm14
        maxsd   %xmm6, %xmm14           # E' = max(W4/rho', smalle)
        movsd   %xmm14, 32(%rdx)

        # e' = max(E' - 0.5*ke, smalle)
        mulsd   %xmm8, %xmm15
        subsd   %xmm15, %xmm14
        maxsd   %xmm6, %xmm14
        movsd   %xmm14, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits

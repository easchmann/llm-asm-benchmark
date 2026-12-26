# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Arguments (System V):
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#
# Operations are kept in the order of the reference formula, and no FMA is
# used, so results round the same way as the reference.

        .section .rodata
        .align 16
.Lsignmask:
        .quad 0x8000000000000000, 0x8000000000000000
.Lhalf:
        .double 0.5

        .text

# Compute W[k] for k = 1..4 into \dst.
# xmm8 = rho0, xmm9 = rho, xmm7 = -(dt/dx).
# r8 = s0 cell, r9 = s cell, rcx = flux at the cell's left face.
.macro COMP k, dst
        movsd   8*\k(%r8), %xmm10
        mulsd   %xmm8, %xmm10               # rho0*q0
        mulsd   %xmm2, %xmm10               # c1*U0[k]
        movsd   8*\k(%r9), %xmm11
        mulsd   %xmm9, %xmm11               # rho*q
        mulsd   %xmm3, %xmm11               # c2*Us[k]
        addsd   %xmm11, %xmm10
        movsd   40+8*\k(%rcx), %xmm11
        subsd   8*\k(%rcx), %xmm11          # flux[i+1][k]-flux[i][k]
        mulsd   %xmm7, %xmm11               # -(dt/dx)*diff
        mulsd   %xmm4, %xmm11               # c3*(...)
        addsd   %xmm11, %xmm10
        movapd  %xmm10, \dst
.endm

        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        # xmm7 = -(dt/dx), negated with an exact sign flip
        movapd  %xmm0, %xmm7
        divsd   %xmm1, %xmm7
        xorpd   .Lsignmask(%rip), %xmm7

        movq    %rsi, %r8
        movq    %rdx, %r9
        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        movsd   (%r8), %xmm8                # rho0
        movsd   (%r9), %xmm9                # rho

        # W0 -> xmm0
        movapd  %xmm8, %xmm0
        mulsd   %xmm2, %xmm0                # c1*rho0
        movapd  %xmm9, %xmm11
        mulsd   %xmm3, %xmm11               # c2*rho
        addsd   %xmm11, %xmm0
        movsd   40(%rcx), %xmm11
        subsd   (%rcx), %xmm11
        mulsd   %xmm7, %xmm11
        mulsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm0

        COMP    1, %xmm12
        COMP    2, %xmm13
        COMP    3, %xmm14
        COMP    4, %xmm15

        # rho' = max(W0, smalldens)
        maxsd   %xmm5, %xmm0

        divsd   %xmm0, %xmm12               # vx'
        divsd   %xmm0, %xmm13               # vy'
        divsd   %xmm0, %xmm14               # vz'
        divsd   %xmm0, %xmm15               # W4/rho'
        maxsd   %xmm6, %xmm15               # E'

        # kinetic = 0.5*((vx^2 + vy^2) + vz^2)
        movapd  %xmm12, %xmm10
        mulsd   %xmm12, %xmm10
        movapd  %xmm13, %xmm11
        mulsd   %xmm13, %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm14, %xmm11
        mulsd   %xmm14, %xmm11
        addsd   %xmm11, %xmm10
        mulsd   .Lhalf(%rip), %xmm10

        movapd  %xmm15, %xmm11
        subsd   %xmm10, %xmm11
        maxsd   %xmm6, %xmm11               # e'

        movsd   %xmm0,  0(%r9)
        movsd   %xmm12, 8(%r9)
        movsd   %xmm13, 16(%r9)
        movsd   %xmm14, 24(%r9)
        movsd   %xmm15, 32(%r9)
        movsd   %xmm11, 40(%r9)

        addq    $48, %r8
        addq    $48, %r9
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits

# spark_rkupdate - x86-64, System V, GNU assembler (AT&T syntax)
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Integer args: rdi = n, rsi = s0, rdx = s, rcx = flux
# FP args:      xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#               xmm5 = smalldens, xmm6 = smalle
#
# Scalar SSE2 only. Computes, per cell i:
#   W[k] = c1*U0[k] + c2*Us[k] + c3 * (-(dt/dx) * (F[i+1][k] - F[i][k]))
# following the same operation order/grouping as the literal expression.

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    # ---- dedicated constant registers ----
    movapd  %xmm2, %xmm8                # xmm8  = c1
    movapd  %xmm3, %xmm9                # xmm9  = c2
    divsd   %xmm1, %xmm0                # xmm0  = dt/dx
    pxor    %xmm11, %xmm11
    subsd   %xmm0, %xmm11               # xmm11 = m = -(dt/dx) (exact negation)
                                        # xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
    movsd   .Lhalf(%rip), %xmm13        # xmm13 = 0.5

.Lcell_loop:
    movsd   (%rsi), %xmm14              # xmm14 = rho0
    movsd   (%rdx), %xmm15              # xmm15 = rho

    # ---------------- W[0] (mass) ----------------
    # term = c3 * (m * (F1 - F0))
    movsd   40(%rcx), %xmm0             # F1[0]
    subsd   (%rcx), %xmm0               # dF
    mulsd   %xmm11, %xmm0               # m*dF
    mulsd   %xmm4, %xmm0                # c3 * (m*dF)
    movapd  %xmm14, %xmm7               # U0[0] = rho0
    mulsd   %xmm8, %xmm7                # c1*U0[0]
    movapd  %xmm15, %xmm1               # Us[0] = rho
    mulsd   %xmm9, %xmm1                # c2*Us[0]
    addsd   %xmm1, %xmm7                # c1*U0 + c2*Us
    addsd   %xmm0, %xmm7                # + term = W[0]
    movapd  %xmm7, %xmm0
    maxsd   %xmm5, %xmm0                # xmm0 = rho'

    # ---------------- W[1] (x-momentum) ----------------
    movsd   48(%rcx), %xmm1             # F1[1]
    subsd   8(%rcx), %xmm1              # dF
    mulsd   %xmm11, %xmm1               # m*dF
    mulsd   %xmm4, %xmm1                # term
    movsd   8(%rsi), %xmm2              # vx0
    mulsd   %xmm14, %xmm2               # U0[1] = rho0*vx0
    mulsd   %xmm8, %xmm2                # c1*U0[1]
    movsd   8(%rdx), %xmm7              # vx
    mulsd   %xmm15, %xmm7               # Us[1] = rho*vx
    mulsd   %xmm9, %xmm7                # c2*Us[1]
    addsd   %xmm7, %xmm2
    addsd   %xmm1, %xmm2                # W[1]
    divsd   %xmm0, %xmm2                # vx'
    movsd   %xmm2, 8(%rdx)              # store vx'

    # ---------------- W[2] (y-momentum) ----------------
    movsd   56(%rcx), %xmm1             # F1[2]
    subsd   16(%rcx), %xmm1             # dF
    mulsd   %xmm11, %xmm1
    mulsd   %xmm4, %xmm1                # term
    movsd   16(%rsi), %xmm3             # vy0
    mulsd   %xmm14, %xmm3               # U0[2]
    mulsd   %xmm8, %xmm3
    movsd   16(%rdx), %xmm7             # vy
    mulsd   %xmm15, %xmm7               # Us[2]
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm3
    addsd   %xmm1, %xmm3                # W[2]
    divsd   %xmm0, %xmm3                # vy'
    movsd   %xmm3, 16(%rdx)             # store vy'

    # ---------------- W[3] (z-momentum) ----------------
    movsd   64(%rcx), %xmm1             # F1[3]
    subsd   24(%rcx), %xmm1             # dF
    mulsd   %xmm11, %xmm1
    mulsd   %xmm4, %xmm1                # term
    movsd   24(%rsi), %xmm7             # vz0
    mulsd   %xmm14, %xmm7               # U0[3]
    mulsd   %xmm8, %xmm7
    movsd   24(%rdx), %xmm10            # vz
    mulsd   %xmm15, %xmm10              # Us[3]
    mulsd   %xmm9, %xmm10
    addsd   %xmm10, %xmm7
    addsd   %xmm1, %xmm7                # W[3]
    divsd   %xmm0, %xmm7                # vz'
    movsd   %xmm7, 24(%rdx)             # store vz'

    # ---------------- W[4] (energy) ----------------
    movsd   72(%rcx), %xmm2             # F1[4]
    subsd   32(%rcx), %xmm2             # dF
    mulsd   %xmm11, %xmm2
    mulsd   %xmm4, %xmm2                # term
    movsd   32(%rsi), %xmm7             # E0
    mulsd   %xmm14, %xmm7               # U0[4] = rho0*E0
    mulsd   %xmm8, %xmm7
    movsd   32(%rdx), %xmm10            # E
    mulsd   %xmm15, %xmm10              # Us[4] = rho*E
    mulsd   %xmm9, %xmm10
    addsd   %xmm10, %xmm7
    addsd   %xmm2, %xmm7                # W[4]
    divsd   %xmm0, %xmm7                # W[4]/rho'
    maxsd   %xmm6, %xmm7                # xmm7 = E'

    # ---------------- e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle) ----
    movsd   8(%rdx), %xmm1              # vx'
    mulsd   %xmm1, %xmm1                # vx'^2
    movsd   16(%rdx), %xmm10            # vy'
    mulsd   %xmm10, %xmm10              # vy'^2
    addsd   %xmm10, %xmm1
    movsd   24(%rdx), %xmm2             # vz'
    mulsd   %xmm2, %xmm2                # vz'^2
    addsd   %xmm2, %xmm1
    mulsd   %xmm13, %xmm1               # 0.5*(sum of squares)
    movapd  %xmm7, %xmm3
    subsd   %xmm1, %xmm3                # E' - 0.5*(...)
    maxsd   %xmm6, %xmm3                # xmm3 = e'

    # ---------------- store remaining outputs ----------------
    movsd   %xmm0, (%rdx)               # density
    movsd   %xmm7, 32(%rdx)             # total energy per mass
    movsd   %xmm3, 40(%rdx)             # internal energy per mass

    # advance pointers: cell stride 6 doubles (48 bytes), face stride 5 (40 bytes)
    add     $48, %rsi
    add     $48, %rdx
    add     $40, %rcx
    dec     %rdi
    jnz     .Lcell_loop
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

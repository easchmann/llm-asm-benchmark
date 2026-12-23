    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle)
#
# Integer args:  rdi=n, rsi=s0, rdx=s, rcx=flux
# FP args:       xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3,
#                xmm5=smalldens, xmm6=smalle
#
# Stack locals (relative to rsp after prologue):
#   0(%rsp)  = c1
#   8(%rsp)  = c2
#  16(%rsp)  = factor = -(c3*dt/dx)
#  24(%rsp)  = smalldens
#  32(%rsp)  = smalle
#  40(%rsp)  = 0.5

spark_rkupdate:
    sub     $48, %rsp

    # factor = -(c3 * dt/dx)
    divsd   %xmm1, %xmm0        # xmm0 = dt/dx
    mulsd   %xmm4, %xmm0        # xmm0 = c3*dt/dx
    pxor    %xmm7, %xmm7
    subsd   %xmm0, %xmm7        # xmm7 = -(c3*dt/dx) = factor

    movsd   %xmm2, 0(%rsp)      # c1
    movsd   %xmm3, 8(%rsp)      # c2
    movsd   %xmm7, 16(%rsp)     # factor
    movsd   %xmm5, 24(%rsp)     # smalldens
    movsd   %xmm6, 32(%rsp)     # smalle
    movabs  $0x3FE0000000000000, %rax
    mov     %rax, 40(%rsp)      # 0.5

    test    %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   0(%rsi), %xmm0      # rho0
    movsd   8(%rsi), %xmm1      # vx0
    movsd   16(%rsi), %xmm2     # vy0
    movsd   24(%rsi), %xmm3     # vz0
    movsd   32(%rsi), %xmm4     # E0

    movsd   0(%rdx), %xmm5      # rho
    movsd   8(%rdx), %xmm6      # vx
    movsd   16(%rdx), %xmm7     # vy
    movsd   24(%rdx), %xmm8     # vz
    movsd   32(%rdx), %xmm9     # E

    mulsd   %xmm0, %xmm1        # U0_1 = rho0*vx0
    mulsd   %xmm0, %xmm2        # U0_2 = rho0*vy0
    mulsd   %xmm0, %xmm3        # U0_3 = rho0*vz0
    mulsd   %xmm0, %xmm4        # U0_4 = rho0*E0

    mulsd   %xmm5, %xmm6        # Us_1 = rho*vx
    mulsd   %xmm5, %xmm7        # Us_2 = rho*vy
    mulsd   %xmm5, %xmm8        # Us_3 = rho*vz
    mulsd   %xmm5, %xmm9        # Us_4 = rho*E

    movsd   40(%rcx), %xmm10
    subsd   0(%rcx), %xmm10     # diff0
    movsd   48(%rcx), %xmm11
    subsd   8(%rcx), %xmm11     # diff1
    movsd   56(%rcx), %xmm12
    subsd   16(%rcx), %xmm12    # diff2
    movsd   64(%rcx), %xmm13
    subsd   24(%rcx), %xmm13    # diff3
    movsd   72(%rcx), %xmm14
    subsd   32(%rcx), %xmm14    # diff4

    # W0 = c1*U0_0 + c2*Us_0 + factor*diff0   (U0_0=xmm0, Us_0=xmm5)
    movsd   0(%rsp), %xmm15
    mulsd   %xmm0, %xmm15
    movsd   %xmm15, %xmm0
    movsd   8(%rsp), %xmm15
    mulsd   %xmm5, %xmm15
    addsd   %xmm15, %xmm0
    movsd   16(%rsp), %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm0        # xmm0 = W0

    # W1
    movsd   0(%rsp), %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, %xmm1
    movsd   8(%rsp), %xmm15
    mulsd   %xmm6, %xmm15
    addsd   %xmm15, %xmm1
    movsd   16(%rsp), %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm1        # xmm1 = W1

    # W2
    movsd   0(%rsp), %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, %xmm2
    movsd   8(%rsp), %xmm15
    mulsd   %xmm7, %xmm15
    addsd   %xmm15, %xmm2
    movsd   16(%rsp), %xmm15
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm2        # xmm2 = W2

    # W3
    movsd   0(%rsp), %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, %xmm3
    movsd   8(%rsp), %xmm15
    mulsd   %xmm8, %xmm15
    addsd   %xmm15, %xmm3
    movsd   16(%rsp), %xmm15
    mulsd   %xmm13, %xmm15
    addsd   %xmm15, %xmm3        # xmm3 = W3

    # W4
    movsd   0(%rsp), %xmm15
    mulsd   %xmm4, %xmm15
    movsd   %xmm15, %xmm4
    movsd   8(%rsp), %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm4
    movsd   16(%rsp), %xmm15
    mulsd   %xmm14, %xmm15
    addsd   %xmm15, %xmm4        # xmm4 = W4

    # rho' = max(W0, smalldens)
    movsd   24(%rsp), %xmm15
    maxsd   %xmm15, %xmm0        # xmm0 = rho'

    divsd   %xmm0, %xmm1         # vx'
    divsd   %xmm0, %xmm2         # vy'
    divsd   %xmm0, %xmm3         # vz'
    divsd   %xmm0, %xmm4         # Etmp = W4/rho'

    movsd   32(%rsp), %xmm15
    maxsd   %xmm15, %xmm4        # E'

    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5         # vx'^2
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6         # vy'^2
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6         # vz'^2
    addsd   %xmm6, %xmm5         # sum of squares
    movsd   40(%rsp), %xmm6      # 0.5
    mulsd   %xmm6, %xmm5         # ke

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6         # E' - ke
    movsd   32(%rsp), %xmm15
    maxsd   %xmm15, %xmm6        # e'

    movsd   %xmm0, 0(%rdx)
    movsd   %xmm1, 8(%rdx)
    movsd   %xmm2, 16(%rdx)
    movsd   %xmm3, 24(%rdx)
    movsd   %xmm4, 32(%rdx)
    movsd   %xmm6, 40(%rdx)

    add     $48, %rsi
    add     $48, %rdx
    add     $40, %rcx
    dec     %rdi
    jnz     .Lloop

.Ldone:
    add     $48, %rsp
    ret

    .size spark_rkupdate, .-spark_rkupdate

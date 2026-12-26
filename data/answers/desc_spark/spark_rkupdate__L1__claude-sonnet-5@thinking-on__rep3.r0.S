# spark_rkupdate - x86-64 SysV AT&T syntax, SSE2 only
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle);
#
# Integer/pointer args: n->%rdi, s0->%rsi, s->%rdx, flux->%rcx
# FP args: dt->%xmm0, dx->%xmm1, c1->%xmm2, c2->%xmm3, c3->%xmm4,
#          smalldens->%xmm5, smalle->%xmm6
#
# Per-cell constant registers kept across the loop:
#   %xmm2 = c1, %xmm3 = c2, %xmm5 = smalldens, %xmm6 = smalle,
#   %xmm7 = c3 * -(dt/dx)   (computed once before the loop)

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Lret

    # c3s (%xmm7) = c3 * -(dt/dx)
    divsd   %xmm1, %xmm0        # xmm0 = dt/dx
    xorpd   %xmm1, %xmm1
    subsd   %xmm0, %xmm1        # xmm1 = -(dt/dx)
    mulsd   %xmm1, %xmm4        # xmm4 = c3 * -(dt/dx)
    movapd  %xmm4, %xmm7        # xmm7 = c3s

.Lloop:
    movsd   (%rsi), %xmm8       # rho0
    movsd   (%rdx), %xmm9       # rho

    # ---- k = 0 : density/mass ----
    movsd   40(%rcx), %xmm12
    subsd   (%rcx), %xmm12       # diff0
    movapd  %xmm8, %xmm10        # U0_0 = rho0
    movapd  %xmm9, %xmm11        # Us_0 = rho
    mulsd   %xmm2, %xmm10        # c1*U0_0
    mulsd   %xmm3, %xmm11        # c2*Us_0
    mulsd   %xmm7, %xmm12        # c3s*diff0
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10       # W0
    maxsd   %xmm5, %xmm10        # rho' = max(W0, smalldens)
    movapd  %xmm10, %xmm14       # xmm14 = rho'

    # ---- k = 1 : x-momentum ----
    movsd   8(%rsi), %xmm10
    mulsd   %xmm8, %xmm10        # U0_1 = rho0*vx0
    movsd   8(%rdx), %xmm11
    mulsd   %xmm9, %xmm11        # Us_1 = rho*vx
    movsd   48(%rcx), %xmm12
    subsd   8(%rcx), %xmm12      # diff1
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    mulsd   %xmm7, %xmm12
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10       # W1
    divsd   %xmm14, %xmm10       # vx' = W1/rho'
    movapd  %xmm10, %xmm15       # xmm15 = vx'

    # ---- k = 2 : y-momentum ----
    movsd   16(%rsi), %xmm10
    mulsd   %xmm8, %xmm10
    movsd   16(%rdx), %xmm11
    mulsd   %xmm9, %xmm11
    movsd   56(%rcx), %xmm12
    subsd   16(%rcx), %xmm12
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    mulsd   %xmm7, %xmm12
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10       # W2
    divsd   %xmm14, %xmm10       # vy'
    movapd  %xmm10, %xmm0        # xmm0 = vy'

    # ---- k = 3 : z-momentum ----
    movsd   24(%rsi), %xmm10
    mulsd   %xmm8, %xmm10
    movsd   24(%rdx), %xmm11
    mulsd   %xmm9, %xmm11
    movsd   64(%rcx), %xmm12
    subsd   24(%rcx), %xmm12
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    mulsd   %xmm7, %xmm12
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10       # W3
    divsd   %xmm14, %xmm10       # vz'
    movapd  %xmm10, %xmm1        # xmm1 = vz'

    # ---- k = 4 : energy ----
    movsd   32(%rsi), %xmm10
    mulsd   %xmm8, %xmm10
    movsd   32(%rdx), %xmm11
    mulsd   %xmm9, %xmm11
    movsd   72(%rcx), %xmm12
    subsd   32(%rcx), %xmm12
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    mulsd   %xmm7, %xmm12
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10       # W4
    divsd   %xmm14, %xmm10       # W4/rho'
    maxsd   %xmm6, %xmm10        # E' = max(W4/rho', smalle)
    movapd  %xmm10, %xmm4        # xmm4 = E'

    # ---- e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) ----
    movapd  %xmm15, %xmm10
    mulsd   %xmm15, %xmm10       # vx'^2
    movapd  %xmm0, %xmm11
    mulsd   %xmm0, %xmm11        # vy'^2
    addsd   %xmm11, %xmm10
    movapd  %xmm1, %xmm12
    mulsd   %xmm1, %xmm12        # vz'^2
    addsd   %xmm12, %xmm10       # sum of squares
    movsd   .Lhalf(%rip), %xmm11
    mulsd   %xmm11, %xmm10       # 0.5 * sumsq
    movapd  %xmm4, %xmm13
    subsd   %xmm10, %xmm13       # E' - 0.5*sumsq
    maxsd   %xmm6, %xmm13        # e'

    # ---- store results ----
    movsd   %xmm14, (%rdx)       # rho'
    movsd   %xmm15, 8(%rdx)      # vx'
    movsd   %xmm0, 16(%rdx)      # vy'
    movsd   %xmm1, 24(%rdx)      # vz'
    movsd   %xmm4, 32(%rdx)      # E'
    movsd   %xmm13, 40(%rdx)     # e'

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Lret:
    ret
    .size spark_rkupdate, .-spark_rkupdate

# spark_riemann --- per-face HLLC Riemann solver with HLLE switch.
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# SysV ABI: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
#
# For face f: L = qp of cell f-1 (qp + 56*f), R = qm of cell f (qm + 56*(f+1)).
#
# Stack frame layout (doubles):
#   UL  : 0    .. 32   (U_L, 5 comps)
#   UR  : 40   .. 72   (U_R, 5 comps)
#   FL  : 80   .. 112  (F_L, 5 comps)
#   FR  : 120  .. 152  (F_R, 5 comps)
#   USL : 160  .. 192  (U*_L, 5 comps)
#   USR : 200  .. 232  (U*_R, 5 comps)
#   half: 320          (0.5 constant)
#   tiny: 328          (saved tiny)

    .text
    .p2align 4
    .globl spark_riemann
    .type  spark_riemann, @function
spark_riemann:
    subq    $336, %rsp
    movabsq $0x3FE0000000000000, %rax     # 0.5 as a double
    movq    %rax, 320(%rsp)
    movsd   %xmm0, 328(%rsp)              # save tiny
    xorps   %xmm15, %xmm15                # zero constant
    leaq    1(%rdi), %r10                 # number of faces = n+1
    leaq    56(%rsi), %rsi                # right state starts at cell 0: qm+56*1

.Lloop:
    movsd   328(%rsp), %xmm0              # tau
    # ---------------- degeneracy test: (0 < rho < tau) or (0 < p < tau) ----
    movsd   (%rdx), %xmm1                 # rhoL
    comisd  %xmm15, %xmm1
    jbe     .Lck_lp                       # rhoL <= 0 -> not in (0,tau)
    comisd  %xmm1, %xmm0                  # tau ? rhoL
    ja      .Lzero                        # tau > rhoL -> 0<rhoL<tau
.Lck_lp:
    movsd   32(%rdx), %xmm1               # pL
    comisd  %xmm15, %xmm1
    jbe     .Lck_rr
    comisd  %xmm1, %xmm0
    ja      .Lzero
.Lck_rr:
    movsd   (%rsi), %xmm1                 # rhoR
    comisd  %xmm15, %xmm1
    jbe     .Lck_rp
    comisd  %xmm1, %xmm0
    ja      .Lzero
.Lck_rp:
    movsd   32(%rsi), %xmm1               # pR
    comisd  %xmm15, %xmm1
    jbe     .Lcomp
    comisd  %xmm1, %xmm0
    ja      .Lzero

.Lcomp:
    # ------------- left state (cell f-1, at rdx): UL, FL -------------
    movsd   (%rdx), %xmm1                 # rhoL
    movsd   8(%rdx), %xmm2                # uL
    movsd   16(%rdx), %xmm3               # vL
    movsd   24(%rdx), %xmm4               # wL
    movsd   32(%rdx), %xmm5               # pL
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6                  # t = rhoL*uL
    movapd  %xmm2, %xmm8
    mulsd   %xmm2, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9
    mulsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8                  # |uL|^2
    mulsd   %xmm1, %xmm8
    mulsd   320(%rsp), %xmm8
    addsd   48(%rdx), %xmm8               # E_L
    movsd   %xmm6, 80(%rsp)               # FL0 = rhoL*uL
    movapd  %xmm6, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm9, 88(%rsp)               # FL1 = rhoL*uL^2 + pL
    movapd  %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, 96(%rsp)               # FL2
    movapd  %xmm6, %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, 104(%rsp)              # FL3
    movapd  %xmm8, %xmm9
    addsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, 112(%rsp)              # FL4 = (E_L+pL)*uL
    movsd   %xmm1, 0(%rsp)                # UL0 = rhoL
    movsd   %xmm6, 8(%rsp)                # UL1 = rhoL*uL
    movapd  %xmm1, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, 16(%rsp)               # UL2
    movapd  %xmm1, %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, 24(%rsp)               # UL3
    movsd   %xmm8, 32(%rsp)               # UL4 = E_L

    # ------------- right state (cell f, at rsi): UR, FR -------------
    movsd   (%rsi), %xmm1                 # rhoR
    movsd   8(%rsi), %xmm2                # uR
    movsd   16(%rsi), %xmm3               # vR
    movsd   24(%rsi), %xmm4               # wR
    movsd   32(%rsi), %xmm5               # pR
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6                  # t = rhoR*uR
    movapd  %xmm2, %xmm8
    mulsd   %xmm2, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9
    mulsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8                  # |uR|^2
    mulsd   %xmm1, %xmm8
    mulsd   320(%rsp), %xmm8
    addsd   48(%rsi), %xmm8               # E_R
    movsd   %xmm6, 120(%rsp)              # FR0 = rhoR*uR
    movapd  %xmm6, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm9, 128(%rsp)              # FR1
    movapd  %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, 136(%rsp)              # FR2
    movapd  %xmm6, %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, 144(%rsp)              # FR3
    movapd  %xmm8, %xmm9
    addsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, 152(%rsp)              # FR4 = (E_R+pR)*uR
    movsd   %xmm1, 40(%rsp)               # UR0 = rhoR
    movsd   %xmm6, 48(%rsp)               # UR1 = rhoR*uR
    movapd  %xmm1, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, 56(%rsp)               # UR2
    movapd  %xmm1, %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, 64(%rsp)               # UR3
    movsd   %xmm8, 72(%rsp)               # UR4 = E_R

    # ------------- wave speeds -------------
    movsd   40(%rdx), %xmm1               # gammaL
    mulsd   32(%rdx), %xmm1
    divsd   (%rdx), %xmm1
    sqrtsd  %xmm1, %xmm1                  # cL
    movsd   40(%rsi), %xmm2               # gammaR
    mulsd   32(%rsi), %xmm2
    divsd   (%rsi), %xmm2
    sqrtsd  %xmm2, %xmm2                  # cR
    movsd   8(%rdx), %xmm3                # uL
    movsd   8(%rsi), %xmm4                # uR
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5                  # uL - cL
    movapd  %xmm4, %xmm6
    subsd   %xmm2, %xmm6                  # uR - cR
    minsd   %xmm6, %xmm5                  # S_L
    movapd  %xmm3, %xmm7
    addsd   %xmm1, %xmm7                  # uL + cL
    movapd  %xmm4, %xmm8
    addsd   %xmm2, %xmm8                  # uR + cR
    maxsd   %xmm8, %xmm7                  # S_R

    # ------------- NL, NR -------------
    movapd  %xmm5, %xmm8
    subsd   %xmm3, %xmm8                  # NL = S_L - uL
    movapd  %xmm7, %xmm6
    subsd   %xmm4, %xmm6                  # NR = S_R - uR

    # ------------- q* -------------
    movsd   (%rsi), %xmm1                 # rhoR
    movsd   (%rdx), %xmm2                 # rhoL
    movapd  %xmm1, %xmm9
    mulsd   %xmm6, %xmm9                  # rhoR*NR
    movapd  %xmm2, %xmm10
    mulsd   %xmm8, %xmm10                 # rhoL*NL
    subsd   %xmm10, %xmm9                 # denominator
    movapd  %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    mulsd   %xmm6, %xmm0                  # rhoR*uR*NR
    movapd  %xmm2, %xmm10
    mulsd   %xmm3, %xmm10
    mulsd   %xmm8, %xmm10                 # rhoL*uL*NL
    subsd   %xmm10, %xmm0
    addsd   32(%rdx), %xmm0               # + pL
    subsd   32(%rsi), %xmm0               # - pR
    divsd   %xmm9, %xmm0                  # q*

    # ------------- p* = rhoL*NL*(q* - uL) + pL -------------
    movapd  %xmm2, %xmm9
    mulsd   %xmm8, %xmm9                  # rhoL*NL
    movapd  %xmm0, %xmm10
    subsd   %xmm3, %xmm10                 # q* - uL
    mulsd   %xmm10, %xmm9
    addsd   32(%rdx), %xmm9               # p*

    # ------------- U*_L -> 160(%rsp)..192(%rsp) -------------
    movapd  %xmm5, %xmm1
    subsd   %xmm0, %xmm1                  # D_L = S_L - q*
    movapd  %xmm8, %xmm2
    divsd   %xmm1, %xmm2                  # NL/DL
    movsd   (%rdx), %xmm3                 # rhoL
    movapd  %xmm3, %xmm4
    mulsd   %xmm2, %xmm4                  # d_L = rhoL*NL/DL
    movsd   %xmm4, 160(%rsp)              # USL0
    movapd  %xmm4, %xmm10
    mulsd   %xmm0, %xmm10
    movsd   %xmm10, 168(%rsp)             # USL1 = d_L*q*
    movsd   16(%rdx), %xmm10              # vL
    mulsd   %xmm4, %xmm10
    movsd   %xmm10, 176(%rsp)             # USL2
    movsd   24(%rdx), %xmm10              # wL
    mulsd   %xmm4, %xmm10
    movsd   %xmm10, 184(%rsp)             # USL3
    movsd   32(%rsp), %xmm10              # E_L
    mulsd   %xmm8, %xmm10                 # E_L*NL
    movapd  %xmm9, %xmm11
    mulsd   %xmm0, %xmm11                 # p*q*
    addsd   %xmm11, %xmm10
    movsd   32(%rdx), %xmm11              # pL
    mulsd   8(%rdx), %xmm11               # pL*uL
    subsd   %xmm11, %xmm10
    divsd   %xmm1, %xmm10
    movsd   %xmm10, 192(%rsp)             # USL4

    # ------------- U*_R -> 200(%rsp)..232(%rsp) -------------
    movapd  %xmm7, %xmm1
    subsd   %xmm0, %xmm1                  # D_R = S_R - q*
    movapd  %xmm6, %xmm2
    divsd   %xmm1, %xmm2                  # NR/DR
    movsd   (%rsi), %xmm3                 # rhoR
    movapd  %xmm3, %xmm4
    mulsd   %xmm2, %xmm4                  # d_R = rhoR*NR/DR
    movsd   %xmm4, 200(%rsp)              # USR0
    movapd  %xmm4, %xmm10
    mulsd   %xmm0, %xmm10
    movsd   %xmm10, 208(%rsp)             # USR1 = d_R*q*
    movsd   16(%rsi), %xmm10              # vR
    mulsd   %xmm4, %xmm10
    movsd   %xmm10, 216(%rsp)             # USR2
    movsd   24(%rsi), %xmm10              # wR
    mulsd   %xmm4, %xmm10
    movsd   %xmm10, 224(%rsp)             # USR3
    movsd   72(%rsp), %xmm10              # E_R
    mulsd   %xmm6, %xmm10                 # E_R*NR
    movapd  %xmm9, %xmm11
    mulsd   %xmm0, %xmm11                 # p*q*
    addsd   %xmm11, %xmm10
    movsd   32(%rsi), %xmm11              # pR
    mulsd   8(%rsi), %xmm11               # pR*uR
    subsd   %xmm11, %xmm10
    divsd   %xmm1, %xmm10
    movsd   %xmm10, 232(%rsp)             # USR4

    # ------------- pick HLLE or HLLC -------------
    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %rax                  # shock flag of cell f-1
    orq     8(%rcx), %rax                 # shock flag of cell f
    jnz     .Lhlle

.Lhllc:
    comisd  %xmm15, %xmm5                 # S_L >= 0 ?
    jae     .Lc1
    comisd  %xmm15, %xmm0                 # q* >= 0 ?
    jae     .Lc2
    comisd  %xmm15, %xmm7                 # S_R >= 0 ?
    jae     .Lc3
    jmp     .LcpFR

.Lhlle:
    comisd  %xmm15, %xmm5                 # S_L > 0 ?
    ja      .Lc1
    comisd  %xmm15, %xmm7                 # S_R < 0 ?
    jb      .LcpFR
    # fall through: HLLE middle state

.Lh3:
    movapd  %xmm7, %xmm1
    subsd   %xmm5, %xmm1                  # S_R - S_L
    movapd  %xmm7, %xmm2
    mulsd   %xmm5, %xmm2                  # S_R*S_L
    movsd   80(%rsp), %xmm3               # FL0
    mulsd   %xmm7, %xmm3
    movsd   120(%rsp), %xmm4              # FR0
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   40(%rsp), %xmm4               # UR0
    subsd   0(%rsp), %xmm4                # UR0 - UL0
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, 0(%r9)
    movsd   88(%rsp), %xmm3
    mulsd   %xmm7, %xmm3
    movsd   128(%rsp), %xmm4
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   48(%rsp), %xmm4
    subsd   8(%rsp), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, 8(%r9)
    movsd   96(%rsp), %xmm3
    mulsd   %xmm7, %xmm3
    movsd   136(%rsp), %xmm4
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   56(%rsp), %xmm4
    subsd   16(%rsp), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, 16(%r9)
    movsd   104(%rsp), %xmm3
    mulsd   %xmm7, %xmm3
    movsd   144(%rsp), %xmm4
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   64(%rsp), %xmm4
    subsd   24(%rsp), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, 24(%r9)
    movsd   112(%rsp), %xmm3
    mulsd   %xmm7, %xmm3
    movsd   152(%rsp), %xmm4
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   72(%rsp), %xmm4
    subsd   32(%rsp), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, 32(%r9)
    jmp     .Lnext

.Lc1:                                      # F_HLLC(F_L) / HLLE(F_L): copy FL
    movsd   80(%rsp), %xmm1
    movsd   %xmm1, 0(%r9)
    movsd   88(%rsp), %xmm1
    movsd   %xmm1, 8(%r9)
    movsd   96(%rsp), %xmm1
    movsd   %xmm1, 16(%r9)
    movsd   104(%rsp), %xmm1
    movsd   %xmm1, 24(%r9)
    movsd   112(%rsp), %xmm1
    movsd   %xmm1, 32(%r9)
    jmp     .Lnext

.Lc2:                                      # FL + S_L*(USL - UL)
    movsd   160(%rsp), %xmm1
    subsd   0(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   80(%rsp), %xmm1
    movsd   %xmm1, 0(%r9)
    movsd   168(%rsp), %xmm1
    subsd   8(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   88(%rsp), %xmm1
    movsd   %xmm1, 8(%r9)
    movsd   176(%rsp), %xmm1
    subsd   16(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   96(%rsp), %xmm1
    movsd   %xmm1, 16(%r9)
    movsd   184(%rsp), %xmm1
    subsd   24(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   104(%rsp), %xmm1
    movsd   %xmm1, 24(%r9)
    movsd   192(%rsp), %xmm1
    subsd   32(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   112(%rsp), %xmm1
    movsd   %xmm1, 32(%r9)
    jmp     .Lnext

.Lc3:                                      # FR + S_R*(USR - UR)
    movsd   200(%rsp), %xmm1
    subsd   40(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   120(%rsp), %xmm1
    movsd   %xmm1, 0(%r9)
    movsd   208(%rsp), %xmm1
    subsd   48(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   128(%rsp), %xmm1
    movsd   %xmm1, 8(%r9)
    movsd   216(%rsp), %xmm1
    subsd   56(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   136(%rsp), %xmm1
    movsd   %xmm1, 16(%r9)
    movsd   224(%rsp), %xmm1
    subsd   64(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   144(%rsp), %xmm1
    movsd   %xmm1, 24(%r9)
    movsd   232(%rsp), %xmm1
    subsd   72(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   152(%rsp), %xmm1
    movsd   %xmm1, 32(%r9)
    jmp     .Lnext

.LcpFR:                                    # copy FR (also HLLE F_R branch)
    movsd   120(%rsp), %xmm1
    movsd   %xmm1, 0(%r9)
    movsd   128(%rsp), %xmm1
    movsd   %xmm1, 8(%r9)
    movsd   136(%rsp), %xmm1
    movsd   %xmm1, 16(%r9)
    movsd   144(%rsp), %xmm1
    movsd   %xmm1, 24(%r9)
    movsd   152(%rsp), %xmm1
    movsd   %xmm1, 32(%r9)
    jmp     .Lnext

.Lzero:
    xorps   %xmm1, %xmm1
    movsd   %xmm1, 0(%r9)
    movsd   %xmm1, 8(%r9)
    movsd   %xmm1, 16(%r9)
    movsd   %xmm1, 24(%r9)
    movsd   %xmm1, 32(%r9)
    # fall through

.Lnext:
    addq    $56, %rsi
    addq    $56, %rdx
    addq    $8, %rcx
    addq    $40, %r9
    decq    %r10
    jnz     .Lloop
    addq    $336, %rsp
    ret

    .size spark_riemann, .-spark_riemann

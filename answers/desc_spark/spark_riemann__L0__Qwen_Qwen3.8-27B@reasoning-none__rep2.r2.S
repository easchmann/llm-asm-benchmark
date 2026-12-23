.text
.globl spark_riemann
.type spark_riemann, @function

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
# rdi = n
# rsi = qm
# rdx = qp
# rcx = shock
# r8  = hybrid
# xmm0 = tiny
# r9  = flux

spark_riemann:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp

    # Save arguments to stack
    movq    %rdi, 8(%rsp)      # n
    movq    %rsi, 16(%rsp)     # qm
    movq    %rdx, 24(%rsp)     # qp
    movq    %rcx, 32(%rsp)     # shock
    movq    %r8,  40(%rsp)     # hybrid
    movsd   %xmm0, 48(%rsp)    # tiny
    movq    %r9,  56(%rsp)     # flux

    # Load n
    movq    8(%rsp), %r12      # n in r12

    # Loop counter f = 0
    xorl    %eax, %eax

.zero_const:
    # Preload 0.0 and 0.5 constants
    xorpd   %xmm15, %xmm15
    movsd   $0x3fe0000000000000, %xmm14  # 0.5

.loop_top:
    movl    %eax, %r13d        # f in r13
    cmpq    %r13, %r12
    jg      .loop_end

    # L = qp + 7*f
    movq    24(%rsp), %r14
    imulq   $56, %r13
    leaq    0(%r14, %r13), %r14  # L

    # R = qm + 7*(f+1)
    movq    16(%rsp), %rbp
    leaq    56(%rbp, %r13), %rbp  # R (f+1 offset)

    # F = flux + 5*f
    movq    56(%rsp), %r15
    leaq    0(%r15, %r13, 5), %r15  # F (offset by 5*f doubles)

    # Load rL, uL, pL from L
    movsd   0(%r14),  %xmm1    # rL = L[DENS]
    movsd   8(%r14),  %xmm2    # uL = L[VELX]
    movsd   32(%r14), %xmm3    # pL = L[PRES]

    # Load rR, uR, pR from R
    movsd   0(%rbp),  %xmm4    # rR = R[DENS]
    movsd   8(%rbp),  %xmm5    # uR = R[VELX]
    movsd   32(%rbp), %xmm6    # pR = R[PRES]

    # Load tiny
    movsd   48(%rsp), %xmm0    # tiny

    # Check tiny conditions:
    # (rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
    # (pL < tiny && pL > 0) || (pR < tiny && pR > 0)

    # Check rL
    ucomisd %xmm1, %xmm0
    jp      .chk_rR        # NaN
    jb      .zero          # rL < tiny
    ucomisd %xmm15, %xmm1
    jp      .chk_rR
    jbe     .chk_rR        # rL <= 0, not (rL > 0)
    jmp     .zero          # rL < tiny && rL > 0

.chk_rR:
    ucomisd %xmm4, %xmm0
    jp      .chk_pL
    jb      .zero
    ucomisd %xmm15, %xmm4
    jp      .chk_pL
    jbe     .chk_pL
    jmp     .zero

.chk_pL:
    ucomisd %xmm3, %xmm0
    jp      .chk_pR
    jb      .zero
    ucomisd %xmm15, %xmm3
    jp      .chk_pR
    jbe     .chk_pR
    jmp     .zero

.chk_pR:
    ucomisd %xmm6, %xmm0
    jp      .no_tiny
    jb      .zero
    ucomisd %xmm15, %xmm6
    jp      .no_tiny
    jbe     .no_tiny
    jmp     .zero

.no_tiny:
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd   40(%r14), %xmm7    # L[GAMC]
    mulsd   %xmm3, %xmm7       # gamma_L * pL
    divsd   %xmm1, %xmm7       # / rL
    sqrtsd  %xmm7, %xmm7       # cL

    # cR = sqrt(R[GAMC] * pR / rR)
    movsd   40(%rbp), %xmm8    # R[GAMC]
    mulsd   %xmm6, %xmm8       # gamma_R * pR
    divsd   %xmm4, %xmm8       # / rR
    sqrtsd  %xmm8, %xmm8       # cR

    # SL = min(uL - cL, uR - cR)
    movsd   %xmm2, %xmm9       # uL
    subsd   %xmm7, %xmm9       # uL - cL
    movsd   %xmm5, %xmm10      # uR
    subsd   %xmm8, %xmm10      # uR - cR
    minsd   %xmm10, %xmm9      # SL = min
    movsd   %xmm9, 64(%rsp)    # save SL

    # SR = max(uL + cL, uR + cR)
    movsd   %xmm2, %xmm10      # uL
    addsd   %xmm7, %xmm10      # uL + cL
    movsd   %xmm5, %xmm9       # uR
    addsd   %xmm8, %xmm9       # uR + cR
    maxsd   %xmm9, %xmm10      # SR = max
    movsd   %xmm10, 72(%rsp)   # save SR

    # Compute UL
    # UL[0] = rL
    movsd   %xmm1, 80(%rsp)
    # UL[1] = rL * uL
    movsd   %xmm1, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, 88(%rsp)
    # UL[2] = rL * L[VELY]
    movsd   16(%r14), %xmm9
    movsd   %xmm1, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, 96(%rsp)
    # UL[3] = rL * L[VELZ]
    movsd   24(%r14), %xmm9
    movsd   %xmm1, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, 104(%rsp)
    # u2L = uL^2 + vLy^2 + vLz^2
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9       # uL^2
    movsd   16(%r14), %xmm10
    mulsd   %xmm10, %xmm10     # vLy^2
    addsd   %xmm10, %xmm9
    movsd   24(%r14), %xmm10
    mulsd   %xmm10, %xmm10     # vLz^2
    addsd   %xmm10, %xmm9      # u2L
    # UL[4] = 0.5 * rL * u2L + L[RHOE]
    mulsd   %xmm1, %xmm9       # rL * u2L
    mulsd   %xmm14, %xmm9      # 0.5 * rL * u2L
    movsd   56(%r14), %xmm10   # L[RHOE]
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 112(%rsp)

    # Compute UR
    # UR[0] = rR
    movsd   %xmm4, 120(%rsp)
    # UR[1] = rR * uR
    movsd   %xmm4, %xmm9
    mulsd   %xmm5, %xmm9
    movsd   %xmm9, 128(%rsp)
    # UR[2] = rR * R[VELY]
    movsd   16(%rbp), %xmm9
    movsd   %xmm4, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, 136(%rsp)
    # UR[3] = rR * R[VELZ]
    movsd   24(%rbp), %xmm9
    movsd   %xmm4, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, 144(%rsp)
    # u2R = uR^2 + vRy^2 + vRz^2
    movsd   %xmm5, %xmm9
    mulsd   %xmm5, %xmm9       # uR^2
    movsd   16(%rbp), %xmm10
    mulsd   %xmm10, %xmm10     # vRy^2
    addsd   %xmm10, %xmm9
    movsd   24(%rbp), %xmm10
    mulsd   %xmm10, %xmm10     # vRz^2
    addsd   %xmm10, %xmm9      # u2R
    # UR[4] = 0.5 * rR * u2R + R[RHOE]
    mulsd   %xmm4, %xmm9       # rR * u2R
    mulsd   %xmm14, %xmm9      # 0.5 * rR * u2R
    movsd   56(%rbp), %xmm10   # R[RHOE]
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 152(%rsp)

    # Compute FL
    # FL[0] = rL * uL (same as UL[1])
    movsd   88(%rsp), 160(%rsp)
    # FL[1] = FL[0] * uL + pL
    movsd   88(%rsp), %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm3, %xmm9
    movsd   %xmm9, 168(%rsp)
    # FL[2] = FL[0] * L[VELY]
    movsd   88(%rsp), %xmm9
    movsd   16(%r14), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm9, 176(%rsp)
    # FL[3] = FL[0] * L[VELZ]
    movsd   88(%rsp), %xmm9
    movsd   24(%r14), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm9, 184(%rsp)
    # FL[4] = (UL[4] + pL) * uL
    movsd   112(%rsp), %xmm9
    addsd   %xmm3, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, 192(%rsp)

    # Compute FR
    # FR[0] = rR * uR (same as UR[1])
    movsd   128(%rsp), 200(%rsp)
    # FR[1] = FR[0] * uR + pR
    movsd   128(%rsp), %xmm9
    mulsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    movsd   %xmm9, 208(%rsp)
    # FR[2] = FR[0] * R[VELY]
    movsd   128(%rsp), %xmm9
    movsd   16(%rbp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm9, 216(%rsp)
    # FR[3] = FR[0] * R[VELZ]
    movsd   128(%rsp), %xmm9
    movsd   24(%rbp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm9, 224(%rsp)
    # FR[4] = (UR[4] + pR) * uR
    movsd   152(%rsp), %xmm9
    addsd   %xmm6, %xmm9
    mulsd   %xmm5, %xmm9
    movsd   %xmm9, 232(%rsp)

    # Check hybrid && (shock[f] || shock[f+1])
    movq    40(%rsp), %r13     # hybrid
    testq   %r13, %r13
    je      .non_hybrid
    movq    32(%rsp), %r13     # shock
    movl    %eax, %r14d
    movslq  %r14, %r14
    cmpq    $0, (%r13, %r14, 8)
    jne     .hybrid_shock
    addl    $1, %r14d
    movslq  %r14, %r14
    cmpq    $0, (%r13, %r14, 8)
    je      .non_hybrid

.hybrid_shock:
    # Check SL > 0
    movsd   64(%rsp), %xmm9    # SL
    ucomisd %xmm15, %xmm9
    jp      .hybrid_mixed
    jbe     .hybrid_mixed
    # SL > 0: F = FL
    movsd   160(%rsp), %xmm9
    movsd   %xmm9, 0(%r15)
    movsd   168(%rsp), %xmm9
    movsd   %xmm9, 8(%r15)
    movsd   176(%rsp), %xmm9
    movsd   %xmm9, 16(%r15)
    movsd   184(%rsp), %xmm9
    movsd   %xmm9, 24(%r15)
    movsd   192(%rsp), %xmm9
    movsd   %xmm9, 32(%r15)
    jmp     .next

.hybrid_mixed:
    # Check SR < 0
    movsd   72(%rsp), %xmm9    # SR
    ucomisd %xmm15, %xmm9
    jp      .hybrid_hll
    jae     .hybrid_hll
    # SR < 0: F = FR
    movsd   200(%rsp), %xmm9
    movsd   %xmm9, 0(%r15)
    movsd   208(%rsp), %xmm9
    movsd   %xmm9, 8(%r15)
    movsd   216(%rsp), %xmm9
    movsd   %xmm9, 16(%r15)
    movsd   224(%rsp), %xmm9
    movsd   %xmm9, 24(%r15)
    movsd   232(%rsp), %xmm9
    movsd   %xmm9, 32(%r15)
    jmp     .next

.hybrid_hll:
    # F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    movsd   72(%rsp), %xmm9    # SR
    movsd   64(%rsp), %xmm10   # SL
    subsd   %xmm10, %xmm9      # SR - SL
    mulsd   %xmm10, %xmm10     # SL * SL (for later, but we need SR*SL)
    # Actually let's compute step by step
    movsd   72(%rsp), %xmm9    # SR
    movsd   64(%rsp), %xmm10   # SL
    # Compute SR - SL
    movsd   %xmm9, %xmm11
    subsd   %xmm10, %xmm11     # SR - SL

    # v=0
    movsd   160(%rsp), %xmm9   # FL[0]
    movsd   72(%rsp), %xmm10   # SR
    mulsd   %xmm10, %xmm9      # SR * FL[0]
    movsd   200(%rsp), %xmm10  # FR[0]
    movsd   64(%rsp), %xmm12   # SL
    mulsd   %xmm12, %xmm10     # SL * FR[0]
    subsd   %xmm10, %xmm9      # SR*FL[0] - SL*FR[0]
    movsd   120(%rsp), %xmm10  # UR[0]
    movsd   80(%rsp), %xmm12   # UL[0]
    subsd   %xmm12, %xmm10     # UR[0] - UL[0]
    movsd   72(%rsp), %xmm12   # SR
    mulsd   %xmm12, %xmm10     # SR * (UR[0]-UL[0])
    mulsd   64(%rsp), %xmm10   # * SL => SR*SL*(UR[0]-UL[0])
    addsd   %xmm10, %xmm9
    divsd   %xmm11, %xmm9      # / (SR-SL)
    movsd   %xmm9, 0(%r15)

    # v=1
    movsd   168(%rsp), %xmm9
    movsd   72(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   208(%rsp), %xmm10
    movsd   64(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    subsd   %xmm10, %xmm9
    movsd   128(%rsp), %xmm10
    movsd   88(%rsp), %xmm12
    subsd   %xmm12, %xmm10
    movsd   72(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    mulsd   64(%rsp), %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm11, %xmm9
    movsd   %xmm9, 8(%r15)

    # v=2
    movsd   176(%rsp), %xmm9
    movsd   72(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   216(%rsp), %xmm10
    movsd   64(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    subsd   %xmm10, %xmm9
    movsd   136(%rsp), %xmm10
    movsd   96(%rsp), %xmm12
    subsd   %xmm12, %xmm10
    movsd   72(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    mulsd   64(%rsp), %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm11, %xmm9
    movsd   %xmm9, 16(%r15)

    # v=3
    movsd   184(%rsp), %xmm9
    movsd   72(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   224(%rsp), %xmm10
    movsd   64(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    subsd   %xmm10, %xmm9
    movsd   144(%rsp), %xmm10
    movsd   104(%rsp), %xmm12
    subsd   %xmm12, %xmm10
    movsd   72(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    mulsd   64(%rsp), %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm11, %xmm9
    movsd   %xmm9, 24(%r15)

    # v=4
    movsd   192(%rsp), %xmm9
    movsd   72(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   232(%rsp), %xmm10
    movsd   64(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    subsd   %xmm10, %xmm9
    movsd   152(%rsp), %xmm10
    movsd   112(%rsp), %xmm12
    subsd   %xmm12, %xmm10
    movsd   72(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    mulsd   64(%rsp), %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm11, %xmm9
    movsd   %xmm9, 32(%r15)
    jmp     .next

.non_hybrid:
    # Check SL >= 0
    movsd   64(%rsp), %xmm9    # SL
    ucomisd %xmm15, %xmm9
    jp      .do_hll
    jl      .do_hll
    # SL >= 0: F = FL
    movsd   160(%rsp), %xmm9
    movsd   %xmm9, 0(%r15)
    movsd   168(%rsp), %xmm9
    movsd   %xmm9, 8(%r15)
    movsd   176(%rsp), %xmm9
    movsd   %xmm9, 16(%r15)
    movsd   184(%rsp), %xmm9
    movsd   %xmm9, 24(%r15)
    movsd   192(%rsp), %xmm9
    movsd   %xmm9, 32(%r15)
    jmp     .next

.do_hll:
    # Compute qs
    # num = rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
    # den = rR*(SR-uR) - rL*(SL-uL)
    movsd   72(%rsp), %xmm9    # SR
    movsd   %xmm5, %xmm10      # uR
    subsd   %xmm10, %xmm9      # SR - uR
    movsd   200(%rsp), %xmm11  # FR[0] = rR*uR
    mulsd   %xmm9, %xmm11      # rR*uR*(SR-uR)
    movsd   64(%rsp), %xmm9    # SL
    movsd   %xmm2, %xmm10      # uL
    subsd   %xmm10, %xmm9      # SL - uL
    movsd   160(%rsp), %xmm12  # FL[0] = rL*uL
    mulsd   %xmm9, %xmm12      # rL*uL*(SL-uL)
    subsd   %xmm12, %xmm11     # num part
    addsd   %xmm3, %xmm11      # + pL
    subsd   %xmm6, %xmm11      # - pR

    movsd   72(%rsp), %xmm9    # SR
    movsd   %xmm5, %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm4, %xmm12      # rR
    mulsd   %xmm9, %xmm12      # rR*(SR-uR)
    movsd   64(%rsp), %xmm9
    movsd   %xmm2, %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm1, %xmm13      # rL
    mulsd   %xmm9, %xmm13      # rL*(SL-uL)
    subsd   %xmm13, %xmm12     # den

    divsd   %xmm12, %xmm11     # qs = num/den
    movsd   %xmm11, 240(%rsp)  # save qs

    # nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs
    movsd   64(%rsp), %xmm9
    movsd   %xmm2, %xmm10
    subsd   %xmm10, %xmm9      # nL
    movsd   %xmm9, 248(%rsp)   # save nL
    movsd   64(%rsp), %xmm9
    movsd   240(%rsp), %xmm10
    subsd   %xmm10, %xmm9      # dL
    movsd   %xmm9, 256(%rsp)   # save dL

    movsd   72(%rsp), %xmm9
    movsd   %xmm5, %xmm10
    subsd   %xmm10, %xmm9      # nR
    movsd   %xmm9, 264(%rsp)   # save nR
    movsd   72(%rsp), %xmm9
    movsd   240(%rsp), %xmm10
    subsd   %xmm10, %xmm9      # dR
    movsd   %xmm9, 272(%rsp)   # save dR

    # ps = rL * nL * (qs - uL) + pL
    movsd   240(%rsp), %xmm9   # qs
    movsd   %xmm2, %xmm10      # uL
    subsd   %xmm10, %xmm9      # qs - uL
    movsd   %xmm1, %xmm10      # rL
    movsd   248(%rsp), %xmm12  # nL
    mulsd   %xmm12, %xmm10     # rL * nL
    mulsd   %xmm9, %xmm10      # * (qs-uL)
    addsd   %xmm3, %xmm10      # + pL
    movsd   %xmm10, 280(%rsp)  # save ps

    # Check qs >= 0
    movsd   240(%rsp), %xmm9
    ucomisd %xmm15, %xmm9
    jp      .hll_fr
    jl      .hll_fr
    # qs >= 0: S=SL, U=UL, FF=FL

    # US[0] = UL[0] * nL / dL
    movsd   80(%rsp), %xmm9    # UL[0]
    movsd   248(%rsp), %xmm10  # nL
    mulsd   %xmm10, %xmm9
    movsd   256(%rsp), %xmm10  # dL
    divsd   %xmm10, %xmm9
    movsd   %xmm9, 288(%rsp)   # US[0]

    # US[1] = US[0] * qs
    movsd   288(%rsp), %xmm9
    movsd   240(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm9, 296(%rsp)   # US[1]

    # US[2] = UL[2] * nL / dL
    movsd   96(%rsp), %xmm9
    movsd   248(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   256(%rsp), %xmm10
    divsd   %xmm10, %xmm9
    movsd   %xmm9, 304(%rsp)   # US[2]

    # US[3] = UL[3] * nL / dL
    movsd   104(%rsp), %xmm9
    movsd   248(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   256(%rsp), %xmm10
    divsd   %xmm10, %xmm9
    movsd   %xmm9, 312(%rsp)   # US[3]

    # US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
    movsd   112(%rsp), %xmm9
    movsd   248(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   256(%rsp), %xmm10
    divsd   %xmm10, %xmm9
    movsd   280(%rsp), %xmm10  # ps
    movsd   240(%rsp), %xmm12  # qs
    mulsd   %xmm12, %xmm10     # ps * qs
    movsd   %xmm3, %xmm12      # pL
    movsd   %xmm2, %xmm13      # uL
    mulsd   %xmm13, %xmm12     # pL * uL
    subsd   %xmm12, %xmm10     # ps*qs - pL*uL
    movsd   256(%rsp), %xmm12  # dL
    divsd   %xmm12, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 320(%rsp)   # US[4]

    # F[v] = FL[v] + SL * (US[v] - UL[v])
    movsd   64(%rsp), %xmm9    # S = SL

    movsd   160(%rsp), %xmm10  # FL[0]
    movsd   288(%rsp), %xmm12  # US[0]
    movsd   80(%rsp), %xmm13   # UL[0]
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 0(%r15)

    movsd   168(%rsp), %xmm10
    movsd   296(%rsp), %xmm12
    movsd   88(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 8(%r15)

    movsd   176(%rsp), %xmm10
    movsd   304(%rsp), %xmm12
    movsd   96(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 16(%r15)

    movsd   184(%rsp), %xmm10
    movsd   312(%rsp), %xmm12
    movsd   104(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 24(%r15)

    movsd   192(%rsp), %xmm10
    movsd   320(%rsp), %xmm12
    movsd   112(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 32(%r15)
    jmp     .next

.hll_fr:
    # Check SR >= 0
    movsd   72(%rsp), %xmm9
    ucomisd %xmm15, %xmm9
    jp      .hll_fr_out
    jl      .hll_fr_out
    # SR >= 0: S=SR, U=UR, FF=FR

    # US[0] = UR[0] * nR / dR
    movsd   120(%rsp), %xmm9
    movsd   264(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   272(%rsp), %xmm10
    divsd   %xmm10, %xmm9
    movsd   %xmm9, 288(%rsp)

    # US[1] = US[0] * qs
    movsd   288(%rsp), %xmm9
    movsd   240(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm9, 296(%rsp)

    # US[2] = UR[2] * nR / dR
    movsd   136(%rsp), %xmm9
    movsd   264(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   272(%rsp), %xmm10
    divsd   %xmm10, %xmm9
    movsd   %xmm9, 304(%rsp)

    # US[3] = UR[3] * nR / dR
    movsd   144(%rsp), %xmm9
    movsd   264(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   272(%rsp), %xmm10
    divsd   %xmm10, %xmm9
    movsd   %xmm9, 312(%rsp)

    # US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR
    movsd   152(%rsp), %xmm9
    movsd   264(%rsp), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   272(%rsp), %xmm10
    divsd   %xmm10, %xmm9
    movsd   280(%rsp), %xmm10
    movsd   240(%rsp), %xmm12
    mulsd   %xmm12, %xmm10
    movsd   %xmm6, %xmm12
    movsd   %xmm5, %xmm13
    mulsd   %xmm13, %xmm12
    subsd   %xmm12, %xmm10
    movsd   272(%rsp), %xmm12
    divsd   %xmm12, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 320(%rsp)

    # F[v] = FR[v] + SR * (US[v] - UR[v])
    movsd   72(%rsp), %xmm9    # S = SR

    movsd   200(%rsp), %xmm10
    movsd   288(%rsp), %xmm12
    movsd   120(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 0(%r15)

    movsd   208(%rsp), %xmm10
    movsd   296(%rsp), %xmm12
    movsd   128(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 8(%r15)

    movsd   216(%rsp), %xmm10
    movsd   304(%rsp), %xmm12
    movsd   136(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 16(%r15)

    movsd   224(%rsp), %xmm10
    movsd   312(%rsp), %xmm12
    movsd   144(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 24(%r15)

    movsd   232(%rsp), %xmm10
    movsd   320(%rsp), %xmm12
    movsd   152(%rsp), %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 32(%r15)
    jmp     .next

.hll_fr_out:
    # SR < 0: F = FR
    movsd   200(%rsp), %xmm9
    movsd   %xmm9, 0(%r15)
    movsd   208(%rsp), %xmm9
    movsd   %xmm9, 8(%r15)
    movsd   216(%rsp), %xmm9
    movsd   %xmm9, 16(%r15)
    movsd   224(%rsp), %xmm9
    movsd   %xmm9, 24(%r15)
    movsd   232(%rsp), %xmm9
    movsd   %xmm9, 32(%r15)
    jmp     .next

.zero:
    xorpd   %xmm9, %xmm9
    movsd   %xmm9, 0(%r15)
    movsd   %xmm9, 8(%r15)
    movsd   %xmm9, 16(%r15)
    movsd   %xmm9, 24(%r15)
    movsd   %xmm9, 32(%r15)
    jmp     .next

.next:
    addl    $1, %eax
    jmp     .loop_top

.loop_end:
    addq    $320, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_riemann, .-spark_riemann

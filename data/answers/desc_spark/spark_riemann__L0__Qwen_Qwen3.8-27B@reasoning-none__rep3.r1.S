# x86-64 GNU/Linux System V
# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
#
# Calling convention:
#   %rdi = n
#   %rsi = qm
#   %rdx = qp
#   %rcx = shock
#   %r8  = hybrid
#   %xmm0 = tiny
#   %r9  = flux

    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Save inputs
    # n = %rdi
    # qm = %rsi
    # qp = %rdx
    # shock = %rcx
    # hybrid = %r8
    # tiny = %xmm0
    # flux = %r9

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = qm
    movq    %rdx, %r14          # r14 = qp
    movq    %rcx, %r15          # r15 = shock
    movq    %r8, %rbx           # rbx = hybrid
    movsd   %xmm0, -8(%rbp)     # tiny
    movq    %r9, -16(%rbp)      # flux pointer

    # Loop counter
    movq    $0, %rax            # f = 0

    # Constant 0.0 and 0.5
    xorpd   %xmm0, %xmm0
    movaps  %xmm0, -24(%rbp)    # zero

    # 0.5
    movabs  $0x3FE0000000000000, %r11
    movq    %r11, %xmm0
    movsd   %xmm0, -32(%rbp)    # half

.Loop_start:
    cmpq    %rax, %r12
    jg      .Loop_end

    # Compute L = qp + 7*f, R = qm + 7*(f+1), F = flux + 5*f
    # L pointer
    movq    %rax, %rcx
    salq    $3, %rcx            # 8*f
    subq    %rax, %rcx          # 7*f
    addq    %r14, %rcx          # L = qp + 7*f

    # R pointer = L + 7 (since R = qm + 7*(f+1) and we need to use qm base)
    # Actually R = qm + 7*(f+1). Let me recompute.
    movq    %rax, %rdx
    salq    $3, %rdx            # 8*(f+1) approx, let me be careful
    # 7*(f+1) = 7*f + 7
    movq    %rax, %rdx
    imulq   $7, %rdx
    addq    $7, %rdx            # 7*(f+1)
    addq    %r13, %rdx          # R = qm + 7*(f+1)

    # F = flux + 5*f
    movq    -16(%rbp), %rsi     # flux
    movq    %rax, %r10
    imulq   $5, %r10
    addq    %rsi, %r10          # F pointer

    # Save L and R pointers for later use
    movq    %rcx, -40(%rbp)     # save L ptr
    movq    %rdx, -48(%rbp)     # save R ptr
    movq    %r10, -56(%rbp)     # save F ptr

    # Load tiny
    movsd   -8(%rbp), %xmm0     # tiny

    # Check tiny conditions
    # rL = L[0] = *(L)
    movsd   (%rcx), %xmm1       # rL
    # pL = L[4]
    movsd   32(%rcx), %xmm2     # pL
    # rR = R[0]
    movsd   (%rdx), %xmm3       # rR
    # pR = R[4]
    movsd   32(%rdx), %xmm4     # pR

    # Check if any is (0 < x < tiny)
    # rL
    ucomisd %xmm1, %xmm0        # tiny vs rL
    ja      .Check_rR           # if tiny > rL, i.e., rL < tiny
    # rL >= tiny, not tiny
    jmp     .Check_pL
    .Check_rR:
    # rL < tiny, check rL > 0
    xorpd   %xmm5, %xmm5
    ucomisd %xmm1, %xmm5        # 0 vs rL
    ja      .Tiny_hit           # if 0 < rL, then 0 < rL < tiny
    # rL <= 0, not the condition
    .Check_pL:
    # Check pL
    ucomisd %xmm2, %xmm0        # tiny vs pL
    ja      .Check_pL_hit       # if pL < tiny
    jmp     .Check_pR
    .Check_pL_hit:
    ucomisd %xmm2, %xmm5        # 0 vs pL
    ja      .Tiny_hit           # if pL > 0
    .Check_pR:
    ucomisd %xmm4, %xmm0
    ja      .Check_pR_hit
    jmp     .Not_tiny
    .Check_pR_hit:
    ucomisd %xmm4, %xmm5
    ja      .Tiny_hit
    .Not_tiny:
    # Check rR too
    ucomisd %xmm3, %xmm0
    ja      .Check_rR_hit
    jmp     .After_tiny_check
    .Check_rR_hit:
    ucomisd %xmm3, %xmm5
    ja      .Tiny_hit
    .After_tiny_check:
    jmp     .Continue_main

    .Tiny_hit:
    # Set F[v] = 0 for v=0..4
    movq    -56(%rbp), %r10     # F ptr
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, (%r10)
    movsd   %xmm1, 8(%r10)
    movsd   %xmm1, 16(%r10)
    movsd   %xmm1, 24(%r10)
    movsd   %xmm1, 32(%r10)
    jmp     .Next_f

.Continue_main:
    # Load values
    movq    -40(%rbp), %rcx     # L
    movq    -48(%rbp), %rdx     # R

    movsd   (%rcx), %xmm1       # rL
    movsd   8(%rcx), %xmm2      # uL
    movsd   32(%rcx), %xmm3     # pL
    movsd   40(%rcx), %xmm4     # gamma_L

    movsd   (%rdx), %xmm5       # rR
    movsd   8(%rdx), %xmm6      # uR
    movsd   32(%rdx), %xmm7     # pR
    movsd   40(%rdx), %xmm8     # gamma_R

    # cL = sqrt(gamma_L * pL / rL)
    mulsd   %xmm3, %xmm4        # gamma_L * pL
    divsd   %xmm1, %xmm4        # / rL
    sqrtsd  %xmm4, %xmm4        # cL

    # cR = sqrt(gamma_R * pR / rR)
    mulsd   %xmm7, %xmm8        # gamma_R * pR
    divsd   %xmm5, %xmm8        # / rR
    sqrtsd  %xmm8, %xmm8        # cR

    # SL = min(uL - cL, uR - cR)
    movsd   %xmm2, %xmm9        # uL
    subsd   %xmm4, %xmm9        # uL - cL
    movsd   %xmm6, %xmm10       # uR
    subsd   %xmm8, %xmm10       # uR - cR
    ucomisd %xmm9, %xmm10
    jae     .SL_from_R
    movsd   %xmm9, %xmm11       # SL = uL - cL
    jmp     .SL_done
    .SL_from_R:
    movsd   %xmm10, %xmm11      # SL = uR - cR
    .SL_done:

    # SR = max(uL + cL, uR + cR)
    movsd   %xmm2, %xmm9
    addsd   %xmm4, %xmm9        # uL + cL
    movsd   %xmm6, %xmm10
    addsd   %xmm8, %xmm10       # uR + cR
    ucomisd %xmm9, %xmm10
    jae     .SR_from_L
    movsd   %xmm10, %xmm12      # SR = uR + cR
    jmp     .SR_done
    .SR_from_L:
    movsd   %xmm9, %xmm12       # SR = uL + cL
    .SR_done:

    # u2L = uL^2 + vL^2 + wL^2
    movsd   16(%rcx), %xmm9     # vL
    movsd   24(%rcx), %xmm10    # wL
    mulsd   %xmm2, %xmm9        # vL^2 (xmm9 was vL, but we need uL^2 first)
    # Let me redo:
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9        # uL^2
    movsd   16(%rcx), %xmm10
    mulsd   %xmm10, %xmm10      # vL^2
    addsd   %xmm10, %xmm9       # uL^2 + vL^2
    movsd   24(%rcx), %xmm10
    mulsd   %xmm10, %xmm10      # wL^2
    addsd   %xmm10, %xmm9       # u2L
    movsd   %xmm9, -64(%rbp)    # save u2L

    # u2R
    movsd   %xmm6, %xmm9
    mulsd   %xmm6, %xmm9        # uR^2
    movsd   16(%rdx), %xmm10
    mulsd   %xmm10, %xmm10      # vR^2
    addsd   %xmm10, %xmm9
    movsd   24(%rdx), %xmm10
    mulsd   %xmm10, %xmm10      # wR^2
    addsd   %xmm10, %xmm9       # u2R
    movsd   %xmm9, -72(%rbp)    # save u2R

    # UL[0] = rL, UL[1] = rL*uL, UL[2] = rL*vL, UL[3] = rL*wL
    # UL[4] = 0.5*rL*u2L + rho_e_L
    movsd   %xmm1, -80(%rbp)    # UL[0] = rL
    mulsd   %xmm2, %xmm1        # rL * uL
    movsd   %xmm1, -88(%rbp)    # UL[1]
    movsd   16(%rcx), %xmm9
    movsd   -80(%rbp), %xmm1    # rL
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -96(%rbp)    # UL[2]
    movsd   24(%rcx), %xmm9
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -104(%rbp)   # UL[3]
    # UL[4]
    movsd   -64(%rbp), %xmm1    # u2L
    movsd   -80(%rbp), %xmm2    # rL
    mulsd   %xmm2, %xmm1
    movsd   -32(%rbp), %xmm2    # 0.5
    mulsd   %xmm2, %xmm1        # 0.5*rL*u2L
    movsd   48(%rcx), %xmm2     # rho_e_L
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -112(%rbp)   # UL[4]

    # UR[0..4]
    movsd   %xmm5, -120(%rbp)   # UR[0] = rR
    movsd   %xmm5, %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, -128(%rbp)   # UR[1]
    movsd   16(%rdx), %xmm9
    movsd   -120(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -136(%rbp)   # UR[2]
    movsd   24(%rdx), %xmm9
    movsd   -120(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -144(%rbp)   # UR[3]
    movsd   -72(%rbp), %xmm1    # u2R
    movsd   -120(%rbp), %xmm2   # rR
    mulsd   %xmm2, %xmm1
    movsd   -32(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rdx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -152(%rbp)   # UR[4]

    # FL[0] = rL*uL = UL[1]
    # FL[1] = FL[0]*uL + pL
    # FL[2] = FL[0]*vL
    # FL[3] = FL[0]*wL
    # FL[4] = (UL[4] + pL) * uL
    movsd   -88(%rbp), %xmm1    # FL[0]
    movsd   %xmm1, -160(%rbp)   # FL[0]
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm2        # FL[0]*uL (since xmm2=FL[0], but we need *uL)
    # Actually FL[1] = FL[0]*uL + pL
    movsd   -88(%rbp), %xmm1    # rL*uL
    movsd   8(%rcx), %xmm2      # uL
    mulsd   %xmm1, %xmm2        # rL*uL*uL
    movsd   32(%rcx), %xmm3     # pL
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -168(%rbp)   # FL[1]
    # FL[2] = FL[0]*vL
    movsd   -88(%rbp), %xmm1
    movsd   16(%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -176(%rbp)   # FL[2]
    # FL[3] = FL[0]*wL
    movsd   -88(%rbp), %xmm1
    movsd   24(%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -184(%rbp)   # FL[3]
    # FL[4] = (UL[4]+pL)*uL
    movsd   -112(%rbp), %xmm1   # UL[4]
    movsd   32(%rcx), %xmm2     # pL
    addsd   %xmm2, %xmm1
    movsd   8(%rcx), %xmm2      # uL
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -192(%rbp)   # FL[4]

    # FR[0..4]
    movsd   -128(%rbp), %xmm1   # FR[0]
    movsd   %xmm1, -200(%rbp)
    movsd   -128(%rbp), %xmm1
    movsd   8(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   32(%rdx), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -208(%rbp)   # FR[1]
    movsd   -128(%rbp), %xmm1
    movsd   16(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -216(%rbp)   # FR[2]
    movsd   -128(%rbp), %xmm1
    movsd   24(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -224(%rbp)   # FR[3]
    movsd   -152(%rbp), %xmm1
    movsd   32(%rdx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   8(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -232(%rbp)   # FR[4]

    # Hybrid check
    testq   %rbx, %rbx
    jz      .No_hybrid

    # Check shock[f] and shock[f+1]
    movq    %rax, %rcx
    salq    $3, %rcx
    addq    %r15, %rcx
    movslq  (%rcx), %rcx
    testq   %rcx, %rcx
    jnz     .Hybrid_path
    movq    %rax, %rcx
    salq    $3, %rcx
    addq    $8, %rcx
    addq    %r15, %rcx
    movslq  (%rcx), %rcx
    testq   %rcx, %rcx
    jz      .No_hybrid

    .Hybrid_path:
    # SL is in xmm11, SR is in xmm12
    # if SL > 0: F = FL
    # else if SR < 0: F = FR
    # else: Roe

    xorpd   %xmm1, %xmm1
    ucomisd %xmm11, %xmm1       # SL vs 0
    ja      .Hyb_SL_pos
    # SL <= 0 or NaN
    ucomisd %xmm1, %xmm12       # 0 vs SR, check SR < 0
    ja      .Hyb_SR_neg
    # Roe average
    .Hyb_roe:
    movq    -56(%rbp), %r10     # F ptr
    # SR - SL
    movsd   %xmm12, %xmm1
    subsd   %xmm11, %xmm1
    movsd   %xmm1, -240(%rbp)   # SR-SL

    # v=0
    movsd   -160(%rbp), %xmm2   # FL[0]
    movsd   %xmm12, %xmm3       # SR
    mulsd   %xmm2, %xmm3        # SR*FL[0]
    movsd   -200(%rbp), %xmm4   # FR[0]
    movsd   %xmm11, %xmm5       # SL
    mulsd   %xmm4, %xmm5        # SL*FR[0]
    subsd   %xmm5, %xmm3        # SR*FL - SL*FR
    movsd   -120(%rbp), %xmm4   # UR[0]
    movsd   -80(%rbp), %xmm5    # UL[0]
    subsd   %xmm5, %xmm4        # UR-UL
    movsd   %xmm12, %xmm5       # SR
    mulsd   %xmm11, %xmm5       # SR*SL
    mulsd   %xmm4, %xmm5        # SR*SL*(UR-UL)
    addsd   %xmm5, %xmm3
    movsd   -240(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, (%r10)

    # v=1
    movsd   -168(%rbp), %xmm2
    movsd   %xmm12, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   -208(%rbp), %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm3
    movsd   -128(%rbp), %xmm4
    movsd   -88(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    movsd   -240(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 8(%r10)

    # v=2
    movsd   -176(%rbp), %xmm2
    movsd   %xmm12, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   -216(%rbp), %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm3
    movsd   -136(%rbp), %xmm4
    movsd   -96(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    movsd   -240(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 16(%r10)

    # v=3
    movsd   -184(%rbp), %xmm2
    movsd   %xmm12, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   -224(%rbp), %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm3
    movsd   -144(%rbp), %xmm4
    movsd   -104(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    movsd   -240(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 24(%r10)

    # v=4
    movsd   -192(%rbp), %xmm2
    movsd   %xmm12, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   -232(%rbp), %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm3
    movsd   -152(%rbp), %xmm4
    movsd   -112(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    movsd   -240(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 32(%r10)
    jmp     .Next_f

    .Hyb_SL_pos:
    movq    -56(%rbp), %r10
    movsd   -160(%rbp), (%r10)
    movsd   -168(%rbp), 8(%r10)
    movsd   -176(%rbp), 16(%r10)
    movsd   -184(%rbp), 24(%r10)
    movsd   -192(%rbp), 32(%r10)
    jmp     .Next_f

    .Hyb_SR_neg:
    movq    -56(%rbp), %r10
    movsd   -200(%rbp), (%r10)
    movsd   -208(%rbp), 8(%r10)
    movsd   -216(%rbp), 16(%r10)
    movsd   -224(%rbp), 24(%r10)
    movsd   -232(%rbp), 32(%r10)
    jmp     .Next_f

    .No_hybrid:
    # if SL >= 0: F = FL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm11, %xmm1
    jae     .Nonhyb_SL_nonneg
    # SL < 0, compute qs

    # qs numerator: rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
    # rR*uR = -128(%rbp)
    movsd   -128(%rbp), %xmm1
    # SR - uR
    movsd   %xmm12, %xmm2
    movsd   8(%rdx), %xmm3     # uR
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2       # rR*uR*(SR-uR)

    # rL*uL = -88(%rbp)
    movsd   -88(%rbp), %xmm1
    movsd   %xmm11, %xmm3       # SL
    movsd   8(%rcx), %xmm4      # uL
    subsd   %xmm4, %xmm3        # SL - uL
    mulsd   %xmm1, %xmm3        # rL*uL*(SL-uL)

    subsd   %xmm3, %xmm2        # numerator so far
    movsd   32(%rcx), %xmm3     # pL
    addsd   %xmm3, %xmm2
    movsd   32(%rdx), %xmm3     # pR
    subsd   %xmm3, %xmm2        # numerator

    # denominator: rR*(SR-uR) - rL*(SL-uL)
    movsd   (%rdx), %xmm3       # rR
    movsd   %xmm12, %xmm4
    movsd   8(%rdx), %xmm5
    subsd   %xmm5, %xmm4        # SR - uR
    mulsd   %xmm3, %xmm4        # rR*(SR-uR)

    movsd   (%rcx), %xmm3       # rL
    movsd   %xmm11, %xmm5
    movsd   8(%rcx), %xmm6
    subsd   %xmm6, %xmm5        # SL - uL
    mulsd   %xmm3, %xmm5        # rL*(SL-uL)

    subsd   %xmm5, %xmm4        # denominator

    divsd   %xmm4, %xmm2        # qs
    movsd   %xmm2, -248(%rbp)

    # nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs
    movsd   %xmm11, %xmm1
    movsd   8(%rcx), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -256(%rbp)   # nL

    movsd   %xmm11, %xmm1
    movsd   -248(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -264(%rbp)   # dL

    movsd   %xmm12, %xmm1
    movsd   8(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -272(%rbp)   # nR

    movsd   %xmm12, %xmm1
    movsd   -248(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -280(%rbp)   # dR

    # ps = rL * nL * (qs - uL) + pL
    movsd   (%rcx), %xmm1       # rL
    movsd   -256(%rbp), %xmm2   # nL
    mulsd   %xmm2, %xmm1
    movsd   -248(%rbp), %xmm2   # qs
    movsd   8(%rcx), %xmm3
    subsd   %xmm3, %xmm2        # qs - uL
    mulsd   %xmm2, %xmm1
    movsd   32(%rcx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -288(%rbp)   # ps

    # if qs >= 0: S=SL, U=UL, FF=FL
    # else if SR >= 0: S=SR, U=UR, FF=FR
    # else: F=FR
    movsd   -248(%rbp), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm1, %xmm2
    jae     .QS_nonneg
    ucomisd %xmm12, %xmm2
    jae     .SR_nonneg
    # F = FR
    movq    -56(%rbp), %r10
    movsd   -200(%rbp), (%r10)
    movsd   -208(%rbp), 8(%r10)
    movsd   -216(%rbp), 16(%r10)
    movsd   -224(%rbp), 24(%r10)
    movsd   -232(%rbp), 32(%r10)
    jmp     .Next_f

    .QS_nonneg:
    # S = SL, U = UL, FF = FL
    # US[0] = UL[0]*nL/dL
    movsd   -80(%rbp), %xmm1
    movsd   -256(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -264(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -296(%rbp)

    # US[1] = US[0]*qs
    movsd   -296(%rbp), %xmm1
    movsd   -248(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -304(%rbp)

    # US[2] = UL[2]*nL/dL
    movsd   -96(%rbp), %xmm1
    movsd   -256(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -264(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -312(%rbp)

    # US[3] = UL[3]*nL/dL
    movsd   -104(%rbp), %xmm1
    movsd   -256(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -264(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -320(%rbp)

    # US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL
    movsd   -112(%rbp), %xmm1
    movsd   -256(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -264(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   -288(%rbp), %xmm2   # ps
    movsd   -248(%rbp), %xmm3   # qs
    mulsd   %xmm3, %xmm2
    movsd   32(%rcx), %xmm3
    movsd   8(%rcx), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    movsd   -264(%rbp), %xmm3
    divsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -328(%rbp)

    # S = SL
    movsd   %xmm11, -336(%rbp)

    # F[v] = FL[v] + S*(US[v] - UL[v])
    movq    -56(%rbp), %r10
    # v=0
    movsd   -160(%rbp), %xmm1
    movsd   -296(%rbp), %xmm2
    movsd   -80(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10)
    # v=1
    movsd   -168(%rbp), %xmm1
    movsd   -304(%rbp), %xmm2
    movsd   -88(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%r10)
    # v=2
    movsd   -176(%rbp), %xmm1
    movsd   -312(%rbp), %xmm2
    movsd   -96(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r10)
    # v=3
    movsd   -184(%rbp), %xmm1
    movsd   -320(%rbp), %xmm2
    movsd   -104(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r10)
    # v=4
    movsd   -192(%rbp), %xmm1
    movsd   -328(%rbp), %xmm2
    movsd   -112(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r10)
    jmp     .Next_f

    .SR_nonneg:
    # S = SR, U = UR, FF = FR
    # US[0] = UR[0]*nR/dR
    movsd   -120(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -280(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -344(%rbp)

    # US[1] = US[0]*qs
    movsd   -344(%rbp), %xmm1
    movsd   -248(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -352(%rbp)

    # US[2] = UR[2]*nR/dR
    movsd   -136(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -280(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -360(%rbp)

    # US[3] = UR[3]*nR/dR
    movsd   -144(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -280(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -368(%rbp)

    # US[4] = UR[4]*nR/dR + (ps*qs - pR*uR)/dR
    movsd   -152(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -280(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   -288(%rbp), %xmm2
    movsd   -248(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   32(%rdx), %xmm3
    movsd   8(%rdx), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    movsd   -280(%rbp), %xmm3
    divsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -376(%rbp)

    # S = SR
    movsd   %xmm12, -336(%rbp)

    # F[v] = FR[v] + S*(US[v] - UR[v])
    movq    -56(%rbp), %r10
    movsd   -200(%rbp), %xmm1
    movsd   -344(%rbp), %xmm2
    movsd   -120(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10)
    movsd   -208(%rbp), %xmm1
    movsd   -352(%rbp), %xmm2
    movsd   -128(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%r10)
    movsd   -216(%rbp), %xmm1
    movsd   -360(%rbp), %xmm2
    movsd   -136(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r10)
    movsd   -224(%rbp), %xmm1
    movsd   -368(%rbp), %xmm2
    movsd   -144(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r10)
    movsd   -232(%rbp), %xmm1
    movsd   -376(%rbp), %xmm2
    movsd   -152(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r10)
    jmp     .Next_f

    .Nonhyb_SL_nonneg:
    movq    -56(%rbp), %r10
    movsd   -160(%rbp), (%r10)
    movsd   -168(%rbp), 8(%r10)
    movsd   -176(%rbp), 16(%r10)
    movsd   -184(%rbp), 24(%r10)
    movsd   -192(%rbp), 32(%r10)
    jmp     .Next_f

    .Next_f:
    addq    $1, %rax
    jmp     .Loop_start

    .Loop_end:
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_riemann, .-spark_riemann

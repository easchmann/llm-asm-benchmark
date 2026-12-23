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
    subq    $416, %rsp

    # Save inputs
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = qm
    movq    %rdx, %r14          # r14 = qp
    movq    %rcx, %r15          # r15 = shock
    movq    %r8, %rbx           # rbx = hybrid
    movsd   %xmm0, -8(%rbp)     # tiny
    movq    %r9, -16(%rbp)      # flux pointer

    # Constant 0.5
    movabs  $0x3FE0000000000000, %r11
    movq    %r11, %xmm0
    movsd   %xmm0, -24(%rbp)    # half

    # Loop counter
    movq    $0, %rax            # f = 0

.Loop_start:
    cmpq    %rax, %r12
    jg      .Loop_end

    # Compute L = qp + 7*f, R = qm + 7*(f+1), F = flux + 5*f
    movq    %rax, %rcx
    imulq   $7, %rcx
    addq    %r14, %rcx          # L = qp + 7*f

    movq    %rax, %rdx
    imulq   $7, %rdx
    addq    $7, %rdx
    addq    %r13, %rdx          # R = qm + 7*(f+1)

    movq    -16(%rbp), %rsi     # flux
    movq    %rax, %r10
    imulq   $5, %r10
    addq    %rsi, %r10          # F pointer

    # Save L and R pointers for later use
    movq    %rcx, -32(%rbp)     # save L ptr
    movq    %rdx, -40(%rbp)     # save R ptr
    movq    %r10, -48(%rbp)     # save F ptr

    # Load tiny
    movsd   -8(%rbp), %xmm0     # tiny

    # Check tiny conditions
    movsd   (%rcx), %xmm1       # rL
    movsd   32(%rcx), %xmm2     # pL
    movsd   (%rdx), %xmm3       # rR
    movsd   32(%rdx), %xmm4     # pR

    xorpd   %xmm5, %xmm5        # zero

    # Check rL < tiny && rL > 0
    ucomisd %xmm0, %xmm1        # rL vs tiny
    jae     .Check_rR           # rL >= tiny
    ucomisd %xmm5, %xmm1        # 0 vs rL
    jae     .Check_rR           # rL <= 0
    jmp     .Tiny_hit

    .Check_rR:
    # Check rR < tiny && rR > 0
    ucomisd %xmm0, %xmm3
    jae     .Check_pL
    ucomisd %xmm5, %xmm3
    jae     .Check_pL
    jmp     .Tiny_hit

    .Check_pL:
    # Check pL < tiny && pL > 0
    ucomisd %xmm0, %xmm2
    jae     .Check_pR
    ucomisd %xmm5, %xmm2
    jae     .Check_pR
    jmp     .Tiny_hit

    .Check_pR:
    # Check pR < tiny && pR > 0
    ucomisd %xmm0, %xmm4
    jae     .After_tiny_check
    ucomisd %xmm5, %xmm4
    jae     .After_tiny_check
    jmp     .Tiny_hit

    .After_tiny_check:
    jmp     .Continue_main

    .Tiny_hit:
    movq    -48(%rbp), %r10
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, (%r10)
    movsd   %xmm1, 8(%r10)
    movsd   %xmm1, 16(%r10)
    movsd   %xmm1, 24(%r10)
    movsd   %xmm1, 32(%r10)
    jmp     .Next_f

.Continue_main:
    movq    -32(%rbp), %rcx     # L
    movq    -40(%rbp), %rdx     # R

    movsd   (%rcx), %xmm1       # rL
    movsd   8(%rcx), %xmm2      # uL
    movsd   32(%rcx), %xmm3     # pL
    movsd   40(%rcx), %xmm4     # gamma_L

    movsd   (%rdx), %xmm5       # rR
    movsd   8(%rdx), %xmm6      # uR
    movsd   32(%rdx), %xmm7     # pR
    movsd   40(%rdx), %xmm8     # gamma_R

    # cL = sqrt(gamma_L * pL / rL)
    mulsd   %xmm3, %xmm4
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4        # cL

    # cR = sqrt(gamma_R * pR / rR)
    mulsd   %xmm7, %xmm8
    divsd   %xmm5, %xmm8
    sqrtsd  %xmm8, %xmm8        # cR

    # SL = min(uL - cL, uR - cR)
    movsd   %xmm2, %xmm9
    subsd   %xmm4, %xmm9        # uL - cL
    movsd   %xmm6, %xmm10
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
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   16(%rcx), %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm9
    movsd   24(%rcx), %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, -56(%rbp)

    # u2R
    movsd   %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    movsd   16(%rdx), %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm9
    movsd   24(%rdx), %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, -64(%rbp)

    # UL[0] = rL
    movsd   %xmm1, -72(%rbp)
    # UL[1] = rL*uL
    movsd   %xmm1, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, -80(%rbp)
    # UL[2] = rL*vL
    movsd   16(%rcx), %xmm9
    movsd   -72(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -88(%rbp)
    # UL[3] = rL*wL
    movsd   24(%rcx), %xmm9
    movsd   -72(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -96(%rbp)
    # UL[4] = 0.5*rL*u2L + rho_e_L
    movsd   -56(%rbp), %xmm1
    movsd   -72(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -24(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rcx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -104(%rbp)

    # UR[0] = rR
    movsd   %xmm5, -112(%rbp)
    # UR[1] = rR*uR
    movsd   %xmm5, %xmm9
    mulsd   %xmm6, %xmm9
    movsd   %xmm9, -120(%rbp)
    # UR[2] = rR*vR
    movsd   16(%rdx), %xmm9
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -128(%rbp)
    # UR[3] = rR*wR
    movsd   24(%rdx), %xmm9
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -136(%rbp)
    # UR[4] = 0.5*rR*u2R + rho_e_R
    movsd   -64(%rbp), %xmm1
    movsd   -112(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -24(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rdx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -144(%rbp)

    # FL[0] = rL*uL = UL[1]
    movsd   -80(%rbp), -152(%rbp)
    # FL[1] = FL[0]*uL + pL
    movsd   -80(%rbp), %xmm1
    movsd   8(%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   32(%rcx), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -160(%rbp)
    # FL[2] = FL[0]*vL
    movsd   -80(%rbp), %xmm1
    movsd   16(%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -168(%rbp)
    # FL[3] = FL[0]*wL
    movsd   -80(%rbp), %xmm1
    movsd   24(%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -176(%rbp)
    # FL[4] = (UL[4]+pL)*uL
    movsd   -104(%rbp), %xmm1
    movsd   32(%rcx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   8(%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -184(%rbp)

    # FR[0] = rR*uR = UR[1]
    movsd   -120(%rbp), -192(%rbp)
    # FR[1] = FR[0]*uR + pR
    movsd   -120(%rbp), %xmm1
    movsd   8(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   32(%rdx), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -200(%rbp)
    # FR[2] = FR[0]*vR
    movsd   -120(%rbp), %xmm1
    movsd   16(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -208(%rbp)
    # FR[3] = FR[0]*wR
    movsd   -120(%rbp), %xmm1
    movsd   24(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -216(%rbp)
    # FR[4] = (UR[4]+pR)*uR
    movsd   -144(%rbp), %xmm1
    movsd   32(%rdx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   8(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -224(%rbp)

    # Hybrid check
    testq   %rbx, %rbx
    jz      .No_hybrid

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
    xorpd   %xmm1, %xmm1
    ucomisd %xmm11, %xmm1
    ja      .Hyb_SL_pos
    ucomisd %xmm1, %xmm12
    ja      .Hyb_SR_neg
    # Roe
    .Hyb_roe:
    movq    -48(%rbp), %r10
    movsd   %xmm12, %xmm1
    subsd   %xmm11, %xmm1
    movsd   %xmm1, -232(%rbp)

    # v=0
    movsd   -152(%rbp), %xmm2
    movsd   %xmm12, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   -192(%rbp), %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm3
    movsd   -112(%rbp), %xmm4
    movsd   -72(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    movsd   -232(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, (%r10)

    # v=1
    movsd   -160(%rbp), %xmm2
    movsd   %xmm12, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   -200(%rbp), %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm3
    movsd   -120(%rbp), %xmm4
    movsd   -80(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   %xmm11, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    movsd   -232(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 8(%r10)

    # v=2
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
    movsd   -232(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 16(%r10)

    # v=3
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
    movsd   -232(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 24(%r10)

    # v=4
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
    movsd   -232(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 32(%r10)
    jmp     .Next_f

    .Hyb_SL_pos:
    movq    -48(%rbp), %r10
    movsd   -152(%rbp), (%r10)
    movsd   -160(%rbp), 8(%r10)
    movsd   -168(%rbp), 16(%r10)
    movsd   -176(%rbp), 24(%r10)
    movsd   -184(%rbp), 32(%r10)
    jmp     .Next_f

    .Hyb_SR_neg:
    movq    -48(%rbp), %r10
    movsd   -192(%rbp), (%r10)
    movsd   -200(%rbp), 8(%r10)
    movsd   -208(%rbp), 16(%r10)
    movsd   -216(%rbp), 24(%r10)
    movsd   -224(%rbp), 32(%r10)
    jmp     .Next_f

    .No_hybrid:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm11, %xmm1
    jae     .Nonhyb_SL_nonneg

    # qs numerator
    movsd   -120(%rbp), %xmm1
    movsd   %xmm12, %xmm2
    movsd   8(%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2

    movsd   -80(%rbp), %xmm1
    movsd   %xmm11, %xmm3
    movsd   8(%rcx), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm1, %xmm3

    subsd   %xmm3, %xmm2
    movsd   32(%rcx), %xmm3
    addsd   %xmm3, %xmm2
    movsd   32(%rdx), %xmm3
    subsd   %xmm3, %xmm2

    # qs denominator
    movsd   (%rdx), %xmm3
    movsd   %xmm12, %xmm4
    movsd   8(%rdx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4

    movsd   (%rcx), %xmm3
    movsd   %xmm11, %xmm5
    movsd   8(%rcx), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5

    subsd   %xmm5, %xmm4

    divsd   %xmm4, %xmm2
    movsd   %xmm2, -240(%rbp)

    # nL = SL - uL
    movsd   %xmm11, %xmm1
    movsd   8(%rcx), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -248(%rbp)

    # dL = SL - qs
    movsd   %xmm11, %xmm1
    movsd   -240(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -256(%rbp)

    # nR = SR - uR
    movsd   %xmm12, %xmm1
    movsd   8(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -264(%rbp)

    # dR = SR - qs
    movsd   %xmm12, %xmm1
    movsd   -240(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -272(%rbp)

    # ps = rL * nL * (qs - uL) + pL
    movsd   (%rcx), %xmm1
    movsd   -248(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -240(%rbp), %xmm2
    movsd   8(%rcx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   32(%rcx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -280(%rbp)

    # if qs >= 0
    movsd   -240(%rbp), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm1, %xmm2
    jae     .QS_nonneg

    # else if SR >= 0
    ucomisd %xmm12, %xmm2
    jae     .SR_nonneg

    # F = FR
    movq    -48(%rbp), %r10
    movsd   -192(%rbp), (%r10)
    movsd   -200(%rbp), 8(%r10)
    movsd   -208(%rbp), 16(%r10)
    movsd   -216(%rbp), 24(%r10)
    movsd   -224(%rbp), 32(%r10)
    jmp     .Next_f

    .QS_nonneg:
    # US[0] = UL[0]*nL/dL
    movsd   -72(%rbp), %xmm1
    movsd   -248(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -256(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -288(%rbp)

    # US[1] = US[0]*qs
    movsd   -288(%rbp), %xmm1
    movsd   -240(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -296(%rbp)

    # US[2] = UL[2]*nL/dL
    movsd   -88(%rbp), %xmm1
    movsd   -248(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -256(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -304(%rbp)

    # US[3] = UL[3]*nL/dL
    movsd   -96(%rbp), %xmm1
    movsd   -248(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -256(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -312(%rbp)

    # US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL
    movsd   -104(%rbp), %xmm1
    movsd   -248(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -256(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   -280(%rbp), %xmm2
    movsd   -240(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   32(%rcx), %xmm3
    movsd   8(%rcx), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    movsd   -256(%rbp), %xmm3
    divsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -320(%rbp)

    movsd   %xmm11, -328(%rbp)

    # F[v] = FL[v] + S*(US[v] - UL[v])
    movq    -48(%rbp), %r10
    movsd   -152(%rbp), %xmm1
    movsd   -288(%rbp), %xmm2
    movsd   -72(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10)
    movsd   -160(%rbp), %xmm1
    movsd   -296(%rbp), %xmm2
    movsd   -80(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%r10)
    movsd   -168(%rbp), %xmm1
    movsd   -304(%rbp), %xmm2
    movsd   -88(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r10)
    movsd   -176(%rbp), %xmm1
    movsd   -312(%rbp), %xmm2
    movsd   -96(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r10)
    movsd   -184(%rbp), %xmm1
    movsd   -320(%rbp), %xmm2
    movsd   -104(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r10)
    jmp     .Next_f

    .SR_nonneg:
    # US[0] = UR[0]*nR/dR
    movsd   -112(%rbp), %xmm1
    movsd   -264(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -272(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -336(%rbp)

    # US[1] = US[0]*qs
    movsd   -336(%rbp), %xmm1
    movsd   -240(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -344(%rbp)

    # US[2] = UR[2]*nR/dR
    movsd   -128(%rbp), %xmm1
    movsd   -264(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -272(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -352(%rbp)

    # US[3] = UR[3]*nR/dR
    movsd   -136(%rbp), %xmm1
    movsd   -264(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -272(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -360(%rbp)

    # US[4] = UR[4]*nR/dR + (ps*qs - pR*uR)/dR
    movsd   -144(%rbp), %xmm1
    movsd   -264(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -272(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   -280(%rbp), %xmm2
    movsd   -240(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   32(%rdx), %xmm3
    movsd   8(%rdx), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    movsd   -272(%rbp), %xmm3
    divsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -368(%rbp)

    movsd   %xmm12, -328(%rbp)

    # F[v] = FR[v] + S*(US[v] - UR[v])
    movq    -48(%rbp), %r10
    movsd   -192(%rbp), %xmm1
    movsd   -336(%rbp), %xmm2
    movsd   -112(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10)
    movsd   -200(%rbp), %xmm1
    movsd   -344(%rbp), %xmm2
    movsd   -120(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%r10)
    movsd   -208(%rbp), %xmm1
    movsd   -352(%rbp), %xmm2
    movsd   -128(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r10)
    movsd   -216(%rbp), %xmm1
    movsd   -360(%rbp), %xmm2
    movsd   -136(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r10)
    movsd   -224(%rbp), %xmm1
    movsd   -368(%rbp), %xmm2
    movsd   -144(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r10)
    jmp     .Next_f

    .Nonhyb_SL_nonneg:
    movq    -48(%rbp), %r10
    movsd   -152(%rbp), (%r10)
    movsd   -160(%rbp), 8(%r10)
    movsd   -168(%rbp), 16(%r10)
    movsd   -176(%rbp), 24(%r10)
    movsd   -184(%rbp), 32(%r10)
    jmp     .Next_f

    .Next_f:
    addq    $1, %rax
    jmp     .Loop_start

    .Loop_end:
    addq    $416, %rsp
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

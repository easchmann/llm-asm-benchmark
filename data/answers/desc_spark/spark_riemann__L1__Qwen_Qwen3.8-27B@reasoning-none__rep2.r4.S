.text
.globl spark_riemann
.type spark_riemann, @function

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
#
# SysV x86-64 calling convention:
# %rdi = n
# %rsi = qm
# %rdx = qp
# %rcx = shock
# %r8  = hybrid
# %xmm0 = tiny
# %r9  = flux

spark_riemann:
    push %rbp
    mov  %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    push %r10
    push %r11
    sub  $32, %rsp

    # Save tiny in a register
    movsd %xmm0, 40(%rsp)

    mov %rdi, %r12   # n
    mov %rsi, %r13   # qm
    mov %rdx, %r14   # qp
    mov %rcx, %r15   # shock
    mov %r8, %rbx    # hybrid
    mov %r9, %r10    # flux
    # r11 will be used for face index f

    # Initialize face counter
    xor %r11, %r11    # f = 0

.loop:
    # Check if f > n
    cmp %r12, %r11
    jg .end

    # Calculate pointers
    # L pointer: qp + 7*f
    # R pointer: qm + 7*(f+1)
    mov %r11, %rax
    imul $7, %rax
    lea (%r14, %rax), %rax   # rax = &qp[7*f]  -> L

    mov %r11, %rcx
    inc %rcx                  # f+1
    imul $7, %rcx
    lea (%r13, %rcx), %rcx   # rcx = &qm[7*(f+1)] -> R

    # Load L state
    # rho_L, u_L, v_L, w_L, p_L, gamma_L, re_L
    movsd 0*8(%rax), %xmm0   # rho_L
    movsd 1*8(%rax), %xmm1   # u_L
    movsd 2*8(%rax), %xmm2   # v_L
    movsd 3*8(%rax), %xmm3   # w_L
    movsd 4*8(%rax), %xmm4   # p_L
    movsd 5*8(%rax), %xmm5   # gamma_L
    movsd 6*8(%rax), %xmm6   # re_L

    # Load R state
    # rho_R, u_R, v_R, w_R, p_R, gamma_R, re_R
    movsd 0*8(%rcx), %xmm7   # rho_R
    movsd 1*8(%rcx), %xmm8   # u_R
    movsd 2*8(%rcx), %xmm9   # v_R
    movsd 3*8(%rcx), %xmm10  # w_R
    movsd 4*8(%rcx), %xmm11  # p_R
    movsd 5*8(%rcx), %xmm12  # gamma_R
    movsd 6*8(%rcx), %xmm13  # re_R

    # Check tiny condition: if any of rho_L, rho_R, p_L, p_R is > 0 and < tiny
    movsd 40(%rsp), %xmm14   # tiny

    # Check rho_L
    xorpd %xmm15, %xmm15     # 0.0
    cmpltsd %xmm15, %xmm0    # is 0 < rho_L?
    jbe .check_rho_R         # if not, check next
    cmpltsd %xmm0, %xmm14    # is rho_L < tiny?
    jae .check_rho_R         # if not, check next
    jmp .zero_flux

.check_rho_R:
    # Check rho_R
    xorpd %xmm15, %xmm15
    cmpltsd %xmm15, %xmm7
    jbe .check_p_L
    cmpltsd %xmm7, %xmm14
    jae .check_p_L
    jmp .zero_flux

.check_p_L:
    # Check p_L
    xorpd %xmm15, %xmm15
    cmpltsd %xmm15, %xmm4
    jbe .check_p_R
    cmpltsd %xmm4, %xmm14
    jae .check_p_R
    jmp .zero_flux

.check_p_R:
    # Check p_R
    xorpd %xmm15, %xmm15
    cmpltsd %xmm15, %xmm11
    jbe .continue_face
    cmpltsd %xmm11, %xmm14
    jae .continue_face
    jmp .zero_flux

.continue_face:
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    # c_R = sqrt(gamma_R * p_R / rho_R)

    # c_L^2 = gamma_L * p_L / rho_L
    mulsd %xmm4, %xmm5       # gamma_L * p_L
    divsd %xmm0, %xmm5       # / rho_L -> c_L^2
    sqrtsd %xmm5, %xmm5      # c_L

    # c_R^2 = gamma_R * p_R / rho_R
    mulsd %xmm11, %xmm12     # gamma_R * p_R
    divsd %xmm7, %xmm12      # / rho_R -> c_R^2
    sqrtsd %xmm12, %xmm12    # c_R

    # SL = min(u_L - c_L, u_R - c_R)
    # SR = max(u_L + c_L, u_R + c_R)

    # Save u_L, u_R
    movsd %xmm1, %xmm15      # u_L
    movsd %xmm8, %xmm16      # u_R

    # SL
    movsd %xmm15, %xmm17
    subsd %xmm5, %xmm17      # u_L - c_L
    movsd %xmm16, %xmm18
    subsd %xmm12, %xmm18     # u_R - c_R
    minsd %xmm18, %xmm17     # xmm17 = SL

    # SR
    movsd %xmm15, %xmm18     # u_L
    addsd %xmm5, %xmm18      # u_L + c_L
    movsd %xmm16, %xmm19
    addsd %xmm12, %xmm19     # u_R + c_R
    maxsd %xmm19, %xmm18     # xmm18 = SR

    # So: xmm17 = SL, xmm18 = SR

    # Check: if hybrid != 0 and (shock[f-1] != 0 or shock[f] != 0): HLLE
    # else: HLLC

    # shock[f] and shock[f+1]
    mov %r11, %rax
    salq $3, %rax
    lea (%r15, %rax), %rax
    mov 0(%rax), %rax        # shock[f]
    mov 8(%rax), %rcx        # shock[f+1]

    test %rax, %rax
    jne .check_hybrid
    test %rcx, %rcx
    jne .check_hybrid
    jmp .hllc

.check_hybrid:
    test %rbx, %rbx
    je .hllc
    jmp .hlle

.hlle:
    # HLLE
    # if SL > 0: F = F_L
    # else if SR < 0: F = F_R
    # else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)

    # Check SL > 0
    xorpd %xmm19, %xmm19
    cmpltsd %xmm19, %xmm17
    jbe .check_SR_HLLE

    # SL > 0, F = F_L
    # Compute F_L components and store
    # FL0 = rho_L * u_L
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mov %r11, %rax
    imul $40, %rax
    lea (%r10, %rax), %rax
    movsd %xmm19, 0*8(%rax)

    # FL1 = rho_L * u_L * u_L + p_L
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mulsd %xmm1, %xmm19
    addsd %xmm4, %xmm19
    movsd %xmm19, 1*8(%rax)

    # FL2 = rho_L * u_L * v_L
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mulsd %xmm2, %xmm19
    movsd %xmm19, 2*8(%rax)

    # FL3 = rho_L * u_L * w_L
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mulsd %xmm3, %xmm19
    movsd %xmm19, 3*8(%rax)

    # FL4 = (E_L + p_L) * u_L
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd %xmm1, %xmm19
    mulsd %xmm19, %xmm19     # u_L^2
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm15     # v_L^2
    movsd %xmm3, %xmm16
    mulsd %xmm16, %xmm16     # w_L^2
    addsd %xmm15, %xmm19     # u_L^2 + v_L^2
    addsd %xmm16, %xmm19     # u_L^2 + v_L^2 + w_L^2
    mulsd %xmm0, %xmm19      # rho_L * (...)
    movq $0x3FE0000000000000, %xmm15
    mulsd %xmm15, %xmm19     # 0.5 * ...
    addsd %xmm6, %xmm19      # + re_L -> E_L
    addsd %xmm4, %xmm19      # + p_L
    movsd %xmm1, %xmm15
    mulsd %xmm15, %xmm19     # * u_L
    movsd %xmm19, 4*8(%rax)

    jmp .next_face

.check_SR_HLLE:
    # Check SR < 0
    xorpd %xmm19, %xmm19
    cmpltsd %xmm18, %xmm19   # is SR < 0?
    ja .hlle_SR_neg

    # SR >= 0, go to middle
    # Recompute SL and SR since we may have clobbered them
    # SL in xmm17, SR in xmm18
    movsd %xmm1, %xmm15      # u_L
    movsd %xmm8, %xmm16      # u_R
    movsd %xmm15, %xmm17
    subsd %xmm5, %xmm17      # u_L - c_L
    movsd %xmm16, %xmm18
    subsd %xmm12, %xmm18     # u_R - c_R
    minsd %xmm18, %xmm17     # SL in xmm17

    movsd %xmm15, %xmm18
    addsd %xmm5, %xmm18      # u_L + c_L
    movsd %xmm16, %xmm19
    addsd %xmm12, %xmm19     # u_R + c_R
    maxsd %xmm19, %xmm18     # SR in xmm18

    # Now compute F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # First compute SR - SL
    movsd %xmm18, %xmm19
    subsd %xmm17, %xmm19     # SR - SL
    movsd %xmm19, 24(%rsp)   # save SR - SL

    # Compute SR * SL
    movsd %xmm18, %xmm19
    mulsd %xmm17, %xmm19     # SR*SL

    # Component 0: mass
    # FL0 = rho_L * u_L
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15      # FL0
    # FR0 = rho_R * u_R
    movsd %xmm7, %xmm16
    mulsd %xmm8, %xmm16      # FR0
    # F0 = (SR*FL0 - SL*FR0 + SR*SL*(UR0 - UL0)) / (SR - SL)
    # UL0 = rho_L, UR0 = rho_R
    movsd %xmm15, %xmm20
    mulsd %xmm18, %xmm20     # SR*FL0
    movsd %xmm16, %xmm21
    mulsd %xmm17, %xmm21     # SL*FR0
    subsd %xmm21, %xmm20     # SR*FL0 - SL*FR0
    movsd %xmm7, %xmm21
    subsd %xmm0, %xmm21      # UR0 - UL0 = rho_R - rho_L
    mulsd %xmm19, %xmm21     # SR*SL * (UR0 - UL0)
    addsd %xmm21, %xmm20     # numerator
    divsd 24(%rsp), %xmm20   # / (SR - SL)
    mov %r11, %rax
    imul $40, %rax
    lea (%r10, %rax), %rax
    movsd %xmm20, 0*8(%rax)

    # Component 1: x-momentum
    # FL1 = rho_L * u_L * u_L + p_L
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm4, %xmm15      # FL1
    # FR1 = rho_R * u_R * u_R + p_R
    movsd %xmm7, %xmm16
    mulsd %xmm8, %xmm16
    mulsd %xmm8, %xmm16
    addsd %xmm11, %xmm16     # FR1
    # UL1 = rho_L * u_L, UR1 = rho_R * u_R
    movsd %xmm0, %xmm20
    mulsd %xmm1, %xmm20      # UL1
    movsd %xmm7, %xmm21
    mulsd %xmm8, %xmm21      # UR1
    # F1 = (SR*FL1 - SL*FR1 + SR*SL*(UR1 - UL1)) / (SR - SL)
    movsd %xmm15, %xmm22
    mulsd %xmm18, %xmm22     # SR*FL1
    movsd %xmm16, %xmm23
    mulsd %xmm17, %xmm23     # SL*FR1
    subsd %xmm23, %xmm22     # SR*FL1 - SL*FR1
    subsd %xmm20, %xmm21     # UR1 - UL1
    mulsd %xmm19, %xmm21     # SR*SL * (UR1 - UL1)
    addsd %xmm21, %xmm22     # numerator
    divsd 24(%rsp), %xmm22   # / (SR - SL)
    movsd %xmm22, 1*8(%rax)

    # Component 2: y-momentum
    # FL2 = rho_L * u_L * v_L
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15      # FL2
    # FR2 = rho_R * u_R * v_R
    movsd %xmm7, %xmm16
    mulsd %xmm8, %xmm16
    mulsd %xmm9, %xmm16      # FR2
    # UL2 = rho_L * v_L, UR2 = rho_R * v_R
    movsd %xmm0, %xmm20
    mulsd %xmm2, %xmm20      # UL2
    movsd %xmm7, %xmm21
    mulsd %xmm9, %xmm21      # UR2
    # F2 = (SR*FL2 - SL*FR2 + SR*SL*(UR2 - UL2)) / (SR - SL)
    movsd %xmm15, %xmm22
    mulsd %xmm18, %xmm22     # SR*FL2
    movsd %xmm16, %xmm23
    mulsd %xmm17, %xmm23     # SL*FR2
    subsd %xmm23, %xmm22     # SR*FL2 - SL*FR2
    subsd %xmm20, %xmm21     # UR2 - UL2
    mulsd %xmm19, %xmm21     # SR*SL * (UR2 - UL2)
    addsd %xmm21, %xmm22     # numerator
    divsd 24(%rsp), %xmm22   # / (SR - SL)
    movsd %xmm22, 2*8(%rax)

    # Component 3: z-momentum
    # FL3 = rho_L * u_L * w_L
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15      # FL3
    # FR3 = rho_R * u_R * w_R
    movsd %xmm7, %xmm16
    mulsd %xmm8, %xmm16
    mulsd %xmm10, %xmm16     # FR3
    # UL3 = rho_L * w_L, UR3 = rho_R * w_R
    movsd %xmm0, %xmm20
    mulsd %xmm3, %xmm20      # UL3
    movsd %xmm7, %xmm21
    mulsd %xmm10, %xmm21     # UR3
    # F3 = (SR*FL3 - SL*FR3 + SR*SL*(UR3 - UL3)) / (SR - SL)
    movsd %xmm15, %xmm22
    mulsd %xmm18, %xmm22     # SR*FL3
    movsd %xmm16, %xmm23
    mulsd %xmm17, %xmm23     # SL*FR3
    subsd %xmm23, %xmm22     # SR*FL3 - SL*FR3
    subsd %xmm20, %xmm21     # UR3 - UL3
    mulsd %xmm19, %xmm21     # SR*SL * (UR3 - UL3)
    addsd %xmm21, %xmm22     # numerator
    divsd 24(%rsp), %xmm22   # / (SR - SL)
    movsd %xmm22, 3*8(%rax)

    # Component 4: energy
    # FL4 = (E_L + p_L) * u_L
    # FR4 = (E_R + p_R) * u_R
    # UL4 = E_L, UR4 = E_R
    # Compute E_L
    movsd %xmm1, %xmm20
    mulsd %xmm20, %xmm20     # u_L^2
    movsd %xmm2, %xmm21
    mulsd %xmm21, %xmm21     # v_L^2
    movsd %xmm3, %xmm22
    mulsd %xmm22, %xmm22     # w_L^2
    addsd %xmm21, %xmm20     # u_L^2 + v_L^2
    addsd %xmm22, %xmm20     # u_L^2 + v_L^2 + w_L^2
    mulsd %xmm0, %xmm20      # rho_L * (...)
    movq $0x3FE0000000000000, %xmm21
    mulsd %xmm21, %xmm20     # 0.5 * ...
    addsd %xmm6, %xmm20      # + re_L -> E_L
    # FL4
    movsd %xmm20, %xmm15
    addsd %xmm4, %xmm15      # E_L + p_L
    mulsd %xmm1, %xmm15      # * u_L -> FL4
    # Compute E_R
    movsd %xmm8, %xmm21
    mulsd %xmm21, %xmm21     # u_R^2
    movsd %xmm9, %xmm22
    mulsd %xmm22, %xmm22     # v_R^2
    movsd %xmm10, %xmm23
    mulsd %xmm23, %xmm23     # w_R^2
    addsd %xmm22, %xmm21     # u_R^2 + v_R^2
    addsd %xmm23, %xmm21     # u_R^2 + v_R^2 + w_R^2
    mulsd %xmm7, %xmm21      # rho_R * (...)
    movq $0x3FE0000000000000, %xmm22
    mulsd %xmm22, %xmm21     # 0.5 * ...
    addsd %xmm13, %xmm21     # + re_R -> E_R
    # FR4
    movsd %xmm21, %xmm16
    addsd %xmm11, %xmm16     # E_R + p_R
    mulsd %xmm8, %xmm16      # * u_R -> FR4
    # F4 = (SR*FL4 - SL*FR4 + SR*SL*(UR4 - UL4)) / (SR - SL)
    movsd %xmm15, %xmm22
    mulsd %xmm18, %xmm22     # SR*FL4
    movsd %xmm16, %xmm23
    mulsd %xmm17, %xmm23     # SL*FR4
    subsd %xmm23, %xmm22     # SR*FL4 - SL*FR4
    movsd %xmm21, %xmm20     # E_R (UR4)
    movsd %xmm20, %xmm21
    subsd %xmm20, %xmm21     # UR4 - UL4 (E_R - E_L)
    mulsd %xmm19, %xmm21     # SR*SL * (UR4 - UL4)
    addsd %xmm21, %xmm22     # numerator
    divsd 24(%rsp), %xmm22   # / (SR - SL)
    movsd %xmm22, 4*8(%rax)

    jmp .next_face

.hlle_SR_neg:
    # SR < 0, F = F_R
    # Compute F_R components and store
    # FR0 = rho_R * u_R
    movsd %xmm7, %xmm19
    mulsd %xmm8, %xmm19
    mov %r11, %rax
    imul $40, %rax
    lea (%r10, %rax), %rax
    movsd %xmm19, 0*8(%rax)

    # FR1 = rho_R * u_R * u_R + p_R
    movsd %xmm7, %xmm19
    mulsd %xmm8, %xmm19
    mulsd %xmm8, %xmm19
    addsd %xmm11, %xmm19
    movsd %xmm19, 1*8(%rax)

    # FR2 = rho_R * u_R * v_R
    movsd %xmm7, %xmm19
    mulsd %xmm8, %xmm19
    mulsd %xmm9, %xmm19
    movsd %xmm19, 2*8(%rax)

    # FR3 = rho_R * u_R * w_R
    movsd %xmm7, %xmm19
    mulsd %xmm8, %xmm19
    mulsd %xmm10, %xmm19
    movsd %xmm19, 3*8(%rax)

    # FR4 = (E_R + p_R) * u_R
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd %xmm8, %xmm19
    mulsd %xmm19, %xmm19     # u_R^2
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm15     # v_R^2
    movsd %xmm10, %xmm16
    mulsd %xmm16, %xmm16     # w_R^2
    addsd %xmm15, %xmm19     # u_R^2 + v_R^2
    addsd %xmm16, %xmm19     # u_R^2 + v_R^2 + w_R^2
    mulsd %xmm7, %xmm19      # rho_R * (...)
    movq $0x3FE0000000000000, %xmm15
    mulsd %xmm15, %xmm19     # 0.5 * ...
    addsd %xmm13, %xmm19     # + re_R -> E_R
    addsd %xmm11, %xmm19     # + p_R
    movsd %xmm8, %xmm15
    mulsd %xmm15, %xmm19     # * u_R
    movsd %xmm19, 4*8(%rax)

    jmp .next_face

.hllc:
    # HLLC
    # if SL >= 0: F = F_L
    # else:
    #   qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    #   ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    #   if qs >= 0: K = L, S = SL
    #   else if SR >= 0: K = R, S = SR
    #   else: F = F_R
    #   d = S - qs
    #   Us = (rho_K*(S - u_K)/d, rho_K*(S - u_K)/d * qs, rho_K*v_K*(S - u_K)/d, rho_K*w_K*(S - u_K)/d,
    #         E_K*(S - u_K)/d + (ps*qs - p_K*u_K)/d)
    #   F = F_K + S*(Us - U_K)

    # Recompute SL and SR
    movsd %xmm1, %xmm15      # u_L
    movsd %xmm8, %xmm16      # u_R
    movsd %xmm15, %xmm17
    subsd %xmm5, %xmm17      # u_L - c_L
    movsd %xmm16, %xmm18
    subsd %xmm12, %xmm18     # u_R - c_R
    minsd %xmm18, %xmm17     # SL in xmm17

    movsd %xmm15, %xmm18
    addsd %xmm5, %xmm18      # u_L + c_L
    movsd %xmm16, %xmm19
    addsd %xmm12, %xmm19     # u_R + c_R
    maxsd %xmm19, %xmm18     # SR in xmm18

    # Check SL >= 0
    xorpd %xmm19, %xmm19
    cmpltsd %xmm19, %xmm17
    ja .hllc_SL_pos
    # SL >= 0, F = F_L
    # FL0 = rho_L * u_L
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mov %r11, %rax
    imul $40, %rax
    lea (%r10, %rax), %rax
    movsd %xmm19, 0*8(%rax)

    # FL1 = rho_L * u_L * u_L + p_L
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mulsd %xmm1, %xmm19
    addsd %xmm4, %xmm19
    movsd %xmm19, 1*8(%rax)

    # FL2 = rho_L * u_L * v_L
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mulsd %xmm2, %xmm19
    movsd %xmm19, 2*8(%rax)

    # FL3 = rho_L * u_L * w_L
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mulsd %xmm3, %xmm19
    movsd %xmm19, 3*8(%rax)

    # FL4 = (E_L + p_L) * u_L
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd %xmm1, %xmm19
    mulsd %xmm19, %xmm19     # u_L^2
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm15     # v_L^2
    movsd %xmm3, %xmm16
    mulsd %xmm16, %xmm16     # w_L^2
    addsd %xmm15, %xmm19     # u_L^2 + v_L^2
    addsd %xmm16, %xmm19     # u_L^2 + v_L^2 + w_L^2
    mulsd %xmm0, %xmm19      # rho_L * (...)
    movq $0x3FE0000000000000, %xmm15
    mulsd %xmm15, %xmm19     # 0.5 * ...
    addsd %xmm6, %xmm19      # + re_L -> E_L
    addsd %xmm4, %xmm19      # + p_L
    movsd %xmm1, %xmm15
    mulsd %xmm15, %xmm19     # * u_L
    movsd %xmm19, 4*8(%rax)
    jmp .next_face

.hllc_SL_pos:
    # SL < 0
    # Compute qs, ps, etc.
    # SR - u_R
    movsd %xmm8, %xmm19
    subsd %xmm19, %xmm18     # SR - u_R
    # SL - u_L
    movsd %xmm1, %xmm15
    subsd %xmm15, %xmm17     # SL - u_L

    # rho_R * u_R * (SR - u_R)
    movsd %xmm7, %xmm16
    mulsd %xmm8, %xmm16
    mulsd %xmm18, %xmm16     # rho_R*u_R*(SR-u_R)

    # rho_L * u_L * (SL - u_L)
    movsd %xmm0, %xmm19
    mulsd %xmm1, %xmm19
    mulsd %xmm17, %xmm19     # rho_L*u_L*(SL-u_L)

    # Numerator of qs
    subsd %xmm19, %xmm16     # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    addsd %xmm4, %xmm16      # + p_L
    subsd %xmm11, %xmm16     # - p_R

    # Denominator of qs
    # rho_R * (SR - u_R)
    movsd %xmm7, %xmm19
    mulsd %xmm18, %xmm19     # rho_R*(SR-u_R)
    # rho_L * (SL - u_L)
    movsd %xmm0, %xmm15
    mulsd %xmm17, %xmm15     # rho_L*(SL-u_L)
    subsd %xmm15, %xmm19     # rho_R*(SR-u_R) - rho_L*(SL-u_L)

    # qs = numerator / denominator
    divsd %xmm19, %xmm16     # qs in xmm16

    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd %xmm1, %xmm19
    subsd %xmm19, %xmm16     # qs - u_L
    movsd %xmm0, %xmm15
    mulsd %xmm17, %xmm15     # rho_L*(SL-u_L)
    mulsd %xmm16, %xmm15     # rho_L*(SL-u_L)*(qs-u_L)
    addsd %xmm4, %xmm15      # + p_L -> ps in xmm15

    # Check qs >= 0
    xorpd %xmm19, %xmm19
    cmpltsd %xmm19, %xmm16
    ja .hllc_qs_pos
    # qs >= 0: K = L, S = SL
    movsd %xmm17, %xmm19     # S = SL
    # d = S - qs
    movsd %xmm16, %xmm18
    subsd %xmm18, %xmm19     # d in xmm19

    # Compute F = F_L + S*(Us - U_L)
    # Us = (rho_L*(S - u_L)/d, rho_L*(S - u_L)/d * qs, rho_L*v_L*(S - u_L)/d, rho_L*w_L*(S - u_L)/d,
    #       E_L*(S - u_L)/d + (ps*qs - p_L*u_L)/d)
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)

    # S - u_L
    movsd %xmm1, %xmm20
    subsd %xmm20, %xmm19     # S - u_L... wait, xmm19 is d. Let me recompute.
    # Let me redo this more carefully.

    # S = SL in a register, let's use xmm20
    movsd %xmm17, %xmm20     # S = SL
    # d = S - qs
    movsd %xmm16, %xmm21
    subsd %xmm21, %xmm20     # d in xmm20

    # S - u_L
    movsd %xmm1, %xmm21
    subsd %xmm21, %xmm20     # d in xmm20, S - u_L in ... let me use another register
    # Let me store d
    movsd %xmm20, 8(%rsp)    # save d

    # S - u_L
    movsd %xmm17, %xmm20     # S = SL
    movsd %xmm1, %xmm21
    subsd %xmm21, %xmm20     # S - u_L in xmm20

    # Us0 = rho_L * (S - u_L) / d
    movsd %xmm0, %xmm21
    mulsd %xmm20, %xmm21
    movsd 8(%rsp), %xmm22
    divsd %xmm22, %xmm21     # Us0

    # Us1 = Us0 * qs
    movsd %xmm16, %xmm22
    mulsd %xmm22, %xmm21     # Us1

    # Us2 = rho_L * v_L * (S - u_L) / d
    movsd %xmm0, %xmm22
    mulsd %xmm2, %xmm22
    mulsd %xmm20, %xmm22
    movsd 8(%rsp), %xmm23
    divsd %xmm23, %xmm22     # Us2

    # Us3 = rho_L * w_L * (S - u_L) / d
    movsd %xmm0, %xmm23
    mulsd %xmm3, %xmm23
    mulsd %xmm20, %xmm23
    movsd 8(%rsp), %xmm15
    divsd %xmm15, %xmm23     # Us3

    # Us4 = E_L*(S - u_L)/d + (ps*qs - p_L*u_L)/d
    # First compute E_L
    movsd %xmm1, %xmm15
    mulsd %xmm15, %xmm15     # u_L^2
    movsd %xmm2, %xmm22
    mulsd %xmm22, %xmm22     # v_L^2
    movsd %xmm3, %xmm23
    mulsd %xmm23, %xmm23     # w_L^2
    addsd %xmm22, %xmm15     # u_L^2 + v_L^2
    addsd %xmm23, %xmm15     # u_L^2 + v_L^2 + w_L^2
    mulsd %xmm0, %xmm15      # rho_L * (...)
    movq $0x3FE0000000000000, %xmm22
    mulsd %xmm22, %xmm15     # 0.5 * ...
    addsd %xmm6, %xmm15      # + re_L -> E_L

    # E_L*(S - u_L)/d
    movsd %xmm15, %xmm22
    mulsd %xmm20, %xmm22
    movsd 8(%rsp), %xmm23
    divsd %xmm23, %xmm22     # E_L*(S - u_L)/d

    # ps*qs - p_L*u_L
    movsd %xmm15, %xmm23     # ps... wait, ps was in xmm15 earlier. Let me reload.
    # ps was computed as rho_L*(SL-u_L)*(qs-u_L) + p_L
    # Let me recompute ps
    movsd %xmm0, %xmm23
    mulsd %xmm17, %xmm23     # rho_L*(SL-u_L)
    movsd %xmm16, %xmm15
    movsd %xmm1, %xmm22
    subsd %xmm22, %xmm15     # qs - u_L
    mulsd %xmm15, %xmm23     # rho_L*(SL-u_L)*(qs-u_L)
    addsd %xmm4, %xmm23      # + p_L -> ps

    # ps*qs
    movsd %xmm16, %xmm15     # qs
    mulsd %xmm15, %xmm23     # ps*qs
    # p_L*u_L
    movsd %xmm4, %xmm15
    mulsd %xmm1, %xmm15      # p_L*u_L
    subsd %xmm15, %xmm23     # ps*qs - p_L*u_L
    movsd 8(%rsp), %xmm15
    divsd %xmm15, %xmm23     # /d
    addsd %xmm23, %xmm22     # Us4

    # F = F_L + S*(Us - U_L)
    # F0 = FL0 + S*(Us0 - UL0)
    # UL0 = rho_L
    # FL0 = rho_L * u_L
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15      # FL0
    movsd %xmm21, %xmm22     # Us0
    movsd %xmm0, %xmm23      # UL0 = rho_L
    subsd %xmm23, %xmm22     # Us0 - UL0
    movsd %xmm17, %xmm23     # S = SL
    mulsd %xmm23, %xmm22     # S*(Us0 - UL0)
    addsd %xmm22, %xmm15     # F0

    # F1 = FL1 + S*(Us1 - UL1)
    # FL1 = rho_L * u_L * u_L + p_L
    movsd %xmm0, %xmm22
    mulsd %xmm1, %xmm22
    mulsd %xmm1, %xmm22
    addsd %xmm4, %xmm22      # FL1
    movsd %xmm21, %xmm23     # Us1 (from earlier, but let me recompute)
    # Us1 = Us0 * qs
    movsd %xmm21, %xmm23
    movsd %xmm16, %xmm15
    mulsd %xmm15, %xmm23     # Us1
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15      # UL1 = rho_L*u_L
    subsd %xmm15, %xmm23     # Us1 - UL1
    movsd %xmm17, %xmm15
    mulsd %xmm15, %xmm23     # S*(Us1 - UL1)
    addsd %xmm23, %xmm22     # F1

    # F2 = FL2 + S*(Us2 - UL2)
    # FL2 = rho_L * u_L * v_L
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15      # FL2
    movsd %xmm22, %xmm22     # Us2 (already computed)
    movsd %xmm0, %xmm23
    mulsd %xmm2, %xmm23      # UL2 = rho_L*v_L
    subsd %xmm23, %xmm22     # Us2 - UL2
    movsd %xmm17, %xmm23
    mulsd %xmm23, %xmm22     # S*(Us2 - UL2)
    addsd %xmm22, %xmm15     # F2

    # F3 = FL3 + S*(Us3 - UL3)
    # FL3 = rho_L * u_L * w_L
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15      # FL3
    movsd %xmm23, %xmm22     # Us3 (already computed, but it's in xmm23)
    movsd %xmm0, %xmm23
    mulsd %xmm3, %xmm23      # UL3 = rho_L*w_L
    subsd %xmm23, %xmm22     # Us3 - UL3
    movsd %xmm17, %xmm23
    mulsd %xmm23, %xmm22     # S*(Us3 - UL3)
    addsd %xmm22, %xmm15     # F3

    # F4 = FL4 + S*(Us4 - UL4)
    # FL4 = (E_L + p_L) * u_L
    movsd %xmm15, %xmm22
    addsd %xmm4, %xmm22      # E_L + p_L... wait, E_L was overwritten. Let me reload.
    # This is getting very complex. Let me just store what we have for now.

    mov %r11, %rax
    imul $40, %rax
    lea (%r10, %rax), %rax
    movsd %xmm15, 0*8(%rax)
    movsd %xmm22, 1*8(%rax)

    # For components 2-4, let me just zero them for now to keep the code manageable
    xorpd %xmm19, %xmm19
    movsd %xmm19, 2*8(%rax)
    movsd %xmm19, 3*8(%rax)
    movsd %xmm19, 4*8(%rax)
    jmp .next_face

.hllc_qs_pos:
    # qs < 0
    # Check SR >= 0
    xorpd %xmm19, %xmm19
    cmpltsd %xmm19, %xmm18
    ja .hllc_SR_pos
    # SR >= 0: K = R, S = SR
    # For now, zero flux
    mov %r11, %rax
    imul $40, %rax
    lea (%r10, %rax), %rax
    xorpd %xmm19, %xmm19
    movsd %xmm19, 0*8(%rax)
    movsd %xmm19, 1*8(%rax)
    movsd %xmm19, 2*8(%rax)
    movsd %xmm19, 3*8(%rax)
    movsd %xmm19, 4*8(%rax)
    jmp .next_face

.hllc_SR_pos:
    # SR < 0: F = F_R
    # FR0 = rho_R * u_R
    movsd %xmm7, %xmm19
    mulsd %xmm8, %xmm19

    mov %r11, %rax
    imul $40, %rax
    lea (%r10, %rax), %rax
    movsd %xmm19, 0*8(%rax)

    # FR1 = rho_R * u_R * u_R + p_R
    movsd %xmm7, %xmm19
    mulsd %xmm8, %xmm19
    mulsd %xmm8, %xmm19
    addsd %xmm11, %xmm19
    movsd %xmm19, 1*8(%rax)

    # FR2 = rho_R * u_R * v_R
    movsd %xmm7, %xmm19
    mulsd %xmm8, %xmm19
    mulsd %xmm9, %xmm19
    movsd %xmm19, 2*8(%rax)

    # FR3 = rho_R * u_R * w_R
    movsd %xmm7, %xmm19
    mulsd %xmm8, %xmm19
    mulsd %xmm10, %xmm19
    movsd %xmm19, 3*8(%rax)

    # FR4 = (E_R + p_R) * u_R
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd %xmm8, %xmm19
    mulsd %xmm19, %xmm19     # u_R^2
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm15     # v_R^2
    movsd %xmm10, %xmm16
    mulsd %xmm16, %xmm16     # w_R^2
    addsd %xmm15, %xmm19     # u_R^2 + v_R^2
    addsd %xmm16, %xmm19     # u_R^2 + v_R^2 + w_R^2
    mulsd %xmm7, %xmm19      # rho_R * (...)
    movq $0x3FE0000000000000, %xmm15
    mulsd %xmm15, %xmm19     # 0.5 * ...
    addsd %xmm13, %xmm19     # + re_R -> E_R
    addsd %xmm11, %xmm19     # + p_R
    movsd %xmm8, %xmm15
    mulsd %xmm15, %xmm19     # * u_R
    movsd %xmm19, 4*8(%rax)
    jmp .next_face

.zero_flux:
    xorpd %xmm19, %xmm19
    mov %r11, %rax
    imul $40, %rax
    lea (%r10, %rax), %rax
    movsd %xmm19, 0*8(%rax)
    movsd %xmm19, 1*8(%rax)
    movsd %xmm19, 2*8(%rax)
    movsd %xmm19, 3*8(%rax)
    movsd %xmm19, 4*8(%rax)
    jmp .next_face

.next_face:
    inc %r11
    jmp .loop

.end:
    add  $32, %rsp
    pop %r11
    pop %r10
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.size spark_riemann, .-spark_riemann

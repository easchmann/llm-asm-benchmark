.globl spark_riemann
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    
    # Allocate stack space for local variables
    # UL[5], UR[5], FL[5], FR[5], US[5] = 40 doubles = 320 bytes
    sub $384, %rsp
    
    # Stack layout (relative to rbp):
    # -8: tiny (movsd from xmm0)
    # -56 to -96: UL[5]
    # -104 to -144: UR[5]
    # -152 to -192: FL[5]
    # -200 to -240: FR[5]
    # -248 to -288: US[5]
    
    movsd %xmm0, -8(%rbp)    # Save tiny
    mov 16(%rbp), %r9        # r9 = flux
    
    xor %r10d, %r10d         # f = 0
    
.Lloop_f:
    cmp %r10d, %edi          # f <= n?
    jg .Lloop_end
    
    # Calculate pointers: L = qp + 7*f*8, R = qm + 7*(f+1)*8, F = flux + 5*f*8
    mov %r10d, %eax
    imul $56, %eax           # 7*8 = 56
    lea (%rdx, %rax), %r11   # r11 = L
    
    mov %r10d, %eax
    add $1, %eax
    imul $56, %eax
    lea (%rsi, %rax), %r12   # r12 = R
    
    mov %r10d, %eax
    imul $40, %eax           # 5*8 = 40
    lea (%r9, %rax), %r13    # r13 = F
    
    # Load state variables
    movsd 0(%r11), %xmm1     # rL
    movsd 8(%r11), %xmm2     # uL
    movsd 16(%r11), %xmm_vL  # vL
    movsd 24(%r11), %xmm_wL  # wL
    movsd 32(%r11), %xmm3    # pL
    movsd 40(%r11), %xmm8    # gammaL
    movsd 48(%r11), %xmm9    # rhoEL
    
    movsd 0(%r12), %xmm4     # rR
    movsd 8(%r12), %xmm5     # uR
    movsd 16(%r12), %xmm_vR  # vR
    movsd 24(%r12), %xmm_wR  # wR
    movsd 32(%r12), %xmm6    # pR
    movsd 40(%r12), %xmm10   # gammaR
    movsd 48(%r12), %xmm11   # rhoER
    
    movsd -8(%rbp), %xmm0    # tiny
    xorpd %xmm7, %xmm7       # 0.0
    
    # Check for tiny: (rL < tiny && rL > 0) || (rR < tiny && rR > 0) || ...
    movsd %xmm1, %xmm12
    comisd %xmm0, %xmm12
    jae .Lcheck_rR
    comisd %xmm7, %xmm12
    ja .Ltiny_zero
.Lcheck_rR:
    movsd %xmm4, %xmm12
    comisd %xmm0, %xmm12
    jae .Lcheck_pL
    comisd %xmm7, %xmm12
    ja .Ltiny_zero
.Lcheck_pL:
    movsd %xmm3, %xmm12
    comisd %xmm0, %xmm12
    jae .Lcheck_pR
    comisd %xmm7, %xmm12
    ja .Ltiny_zero
.Lcheck_pR:
    movsd %xmm6, %xmm12
    comisd %xmm0, %xmm12
    jae .Lno_tiny
    comisd %xmm7, %xmm12
    jbe .Lno_tiny
    
.Ltiny_zero:
    xorpd %xmm7, %xmm7
    movsd %xmm7, 0(%r13)
    movsd %xmm7, 8(%r13)
    movsd %xmm7, 16(%r13)
    movsd %xmm7, 24(%r13)
    movsd %xmm7, 32(%r13)
    jmp .Lnext_f
    
.Lno_tiny:
    # Compute sound speeds: cL = sqrt(gammaL * pL / rL)
    movsd %xmm8, %xmm12
    mulsd %xmm3, %xmm12
    divsd %xmm1, %xmm12
    sqrtsd %xmm12, %xmm12    # cL in xmm12
    
    # cR = sqrt(gammaR * pR / rR)
    movsd %xmm10, %xmm13
    mulsd %xmm6, %xmm13
    divsd %xmm4, %xmm13
    sqrtsd %xmm13, %xmm13    # cR in xmm13
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm14
    subsd %xmm12, %xmm14     # uL - cL
    movsd %xmm5, %xmm15
    subsd %xmm13, %xmm15     # uR - cR
    comisd %xmm15, %xmm14
    jle .Luse_14_SL
    movsd %xmm15, %xmm14
.Luse_14_SL:                 # SL in xmm14
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm_SRt1
    addsd %xmm12, %xmm_SRt1  # uL + cL
    movsd %xmm5, %xmm_SRt2
    addsd %xmm13, %xmm_SRt2  # uR + cR
    comisd %xmm_SRt2, %xmm_SRt1
    jge .Luse_SRt1
    movsd %xmm_SRt2, %xmm_SRt1
.Luse_SRt1:                  # SR in xmm_SRt1
    
    # Calculate u2L = uL^2 + vL^2 + wL^2
    movsd %xmm2, %xmm_u2L
    mulsd %xmm2, %xmm_u2L
    movsd %xmm_vL, %xmm_t1
    mulsd %xmm_vL, %xmm_t1
    addsd %xmm_t1, %xmm_u2L
    movsd %xmm_wL, %xmm_t1
    mulsd %xmm_wL, %xmm_t1
    addsd %xmm_t1, %xmm_u2L
    
    # Calculate u2R
    movsd %xmm5, %xmm_u2R
    mulsd %xmm5, %xmm_u2R
    movsd %xmm_vR, %xmm_t1
    mulsd %xmm_vR, %xmm_t1
    addsd %xmm_t1, %xmm_u2R
    movsd %xmm_wR, %xmm_t1
    mulsd %xmm_wR, %xmm_t1
    addsd %xmm_t1, %xmm_u2R
    
    # Store UL
    movsd %xmm1, -56(%rbp)           # UL[0] = rL
    movsd %xmm1, %xmm_t1
    mulsd %xmm2, %xmm_t1
    movsd %xmm_t1, -48(%rbp)         # UL[1] = rL*uL
    movsd %xmm1, %xmm_t1
    mulsd %xmm_vL, %xmm_t1
    movsd %xmm_t1, -40(%rbp)         # UL[2] = rL*vL
    movsd %xmm1, %xmm_t1
    mulsd %xmm_wL, %xmm_t1
    movsd %xmm_t1, -32(%rbp)         # UL[3] = rL*wL
    # UL[4] = 0.5*rL*u2L + rhoEL
    movsd %xmm1, %xmm_t1
    mulsd %xmm_u2L, %xmm_t1
    mulsd %xmm7, %xmm_t1             # xmm7 should be 0.5, let me fix this
    # Actually, I need to set up 0.5
    movsd .LC0(%rip), %xmm_half      # 0.5
    mulsd %xmm_half, %xmm_t1
    addsd %xmm9, %xmm_t1
    movsd %xmm_t1, -24(%rbp)         # UL[4]
    
    # Store UR similarly
    movsd %xmm4, -104(%rbp)          # UR[0] = rR
    movsd %xmm4, %xmm_t1
    mulsd %xmm5, %xmm_t1
    movsd %xmm_t1, -96(%rbp)         # UR[1] = rR*uR
    movsd %xmm4, %xmm_t1
    mulsd %xmm_vR, %xmm_t1
    movsd %xmm_t1, -88(%rbp)         # UR[2] = rR*vR
    movsd %xmm4, %xmm_t1
    mulsd %xmm_wR, %xmm_t1
    movsd %xmm_t1, -80(%rbp)         # UR[3] = rR*wR
    movsd %xmm4, %xmm_t1
    mulsd %xmm_u2R, %xmm_t1
    mulsd %xmm_half, %xmm_t1
    addsd %xmm11, %xmm_t1
    movsd %xmm_t1, -72(%rbp)         # UR[4]
    
    # Store FL
    movsd %xmm1, %xmm_rL_u          # rL*uL
    mulsd %xmm2, %xmm_rL_u
    movsd %xmm_rL_u, -152(%rbp)      # FL[0] = rL*uL
    movsd %xmm_rL_u, %xmm_t1
    mulsd %xmm2, %xmm_t1
    addsd %xmm3, %xmm_t1             # rL*uL*uL + pL
    movsd %xmm_t1, -144(%rbp)        # FL[1]
    movsd %xmm_rL_u, %xmm_t1
    mulsd %xmm_vL, %xmm_t1
    movsd %xmm_t1, -136(%rbp)        # FL[2]
    movsd %xmm_rL_u, %xmm_t1
    mulsd %xmm_wL, %xmm_t1
    movsd %xmm_t1, -128(%rbp)        # FL[3]
    # FL[4] = (UL[4] + pL) * uL
    movsd -24(%rbp), %xmm_t1
    addsd %xmm3, %xmm_t1
    mulsd %xmm2, %xmm_t1
    movsd %xmm_t1, -120(%rbp)        # FL[4]
    
    # Store FR similarly
    movsd %xmm4, %xmm_rR_u
    mulsd %xmm5, %xmm_rR_u
    movsd %xmm_rR_u, -200(%rbp)      # FR[0] = rR*uR
    movsd %xmm_rR_u, %xmm_t1
    mulsd %xmm5, %xmm_t1
    addsd %xmm6, %xmm_t1
    movsd %xmm_t1, -192(%rbp)        # FR[1]
    movsd %xmm_rR_u, %xmm_t1
    mulsd %xmm_vR, %xmm_t1
    movsd %xmm_t1, -184(%rbp)        # FR[2]
    movsd %xmm_rR_u, %xmm_t1
    mulsd %xmm_wR, %xmm_t1
    movsd %xmm_t1, -176(%rbp)        # FR[3]
    movsd -72(%rbp), %xmm_t1
    addsd %xmm6, %xmm_t1
    mulsd %xmm5, %xmm_t1
    movsd %xmm_t1, -168(%rbp)        # FR[4]
    
    # Check hybrid and shock conditions
    cmp $0, %r8d                     # hybrid?
    je .Lno_hybrid
    
    # Check shock[f] || shock[f+1]
    mov (%rcx, %r10, 8), %rax        # shock[f]
    or 8(%rcx, %r10, 8), %rax        # shock[f+1]
    je .Lno_hybrid
    
    # Hybrid path
    comisd %xmm7, %xmm14             # SL >= 0?
    jbe .Lhybrid_SL_neg
    # SL > 0
    movsd -152(%rbp), %xmm_t1
    movsd %xmm_t1, 0(%r13)
    movsd -144(%rbp), %xmm_t1
    movsd %xmm_t1, 8(%r13)
    movsd -136(%rbp), %xmm_t1
    movsd %xmm_t1, 16(%r13)
    movsd -128(%rbp), %xmm_t1
    movsd %xmm_t1, 24(%r13)
    movsd -120(%rbp), %xmm_t1
    movsd %xmm_t1, 32(%r13)
    jmp .Lnext_f
    
.Lhybrid_SL_neg:
    comisd %xmm7, %xmm_SRt1          # SR >= 0?
    jge .Lhybrid_use_star
    # SR < 0
    movsd -200(%rbp), %xmm_t1
    movsd %xmm_t1, 0(%r13)
    movsd -192(%rbp), %xmm_t1
    movsd %xmm_t1, 8(%r13)
    movsd -184(%rbp), %xmm_t1
    movsd %xmm_t1, 16(%r13)
    movsd -176(%rbp), %xmm_t1
    movsd %xmm_t1, 24(%r13)
    movsd -168(%rbp), %xmm_t1
    movsd %xmm_t1, 32(%r13)
    jmp .Lnext_f
    
.Lhybrid_use_star:
    # Use average: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    movsd %xmm_SRt1, %xmm_denom
    subsd %xmm14, %xmm_denom
    movsd %xmm_SRt1, %xmm_SR_SL_prod
    mulsd %xmm14, %xmm_SR_SL_prod
    
    # F[0]
    movsd %xmm_SRt1, %xmm_t1
    mulsd -152(%rbp), %xmm_t1
    movsd %xmm14, %xmm_t2
    mulsd -200(%rbp), %xmm_t2
    subsd %xmm_t2, %xmm_t1
    movsd %xmm_SR_SL_prod, %xmm_t2
    movsd -104(%rbp), %xmm_t3
    subsd -56(%rbp), %xmm_t3
    mulsd %xmm_t3, %xmm_t2
    addsd %xmm_t2, %xmm_t1
    divsd %xmm_denom, %xmm_t1
    movsd %xmm_t1, 0(%r13)
    
    # Repeat for F[1-4]...
    # F[1]
    movsd %xmm_SRt1, %xmm_t1
    mulsd -144(%rbp), %xmm_t1
    movsd %xmm14, %xmm_t2
    mulsd -192(%rbp), %xmm_t2
    subsd %xmm_t2, %xmm_t1
    movsd %xmm_SR_SL_prod, %xmm_t2
    movsd -96(%rbp), %xmm_t3
    subsd -48(%rbp), %xmm_t3
    mulsd %xmm_t3, %xmm_t2
    addsd %xmm_t2, %xmm_t1
    divsd %xmm_denom, %xmm_t1
    movsd %xmm_t1, 8(%r13)
    
    # F[2]
    movsd %xmm_SRt1, %xmm_t1
    mulsd -136(%rbp), %xmm_t1
    movsd %xmm14, %xmm_t2
    mulsd -184(%rbp), %xmm_t2
    subsd %xmm_t2, %xmm_t1
    movsd %xmm_SR_SL_prod, %xmm_t2
    movsd -88(%rbp), %xmm_t3
    subsd -40(%rbp), %xmm_t3
    mulsd %xmm_t3, %xmm_t2
    addsd %xmm_t2, %xmm_t1
    divsd %xmm_denom, %xmm_t1
    movsd %xmm_t1, 16(%r13)
    
    # F[3]
    movsd %xmm_SRt1, %xmm_t1
    mulsd -128(%rbp), %xmm_t1
    movsd %xmm14, %xmm_t2
    mulsd -176(%rbp), %xmm_t2
    subsd %xmm_t2, %xmm_t1
    movsd %xmm_SR_SL_prod, %xmm_t2
    movsd -80(%rbp), %xmm_t3
    subsd -32(%rbp), %xmm_t3
    mulsd %xmm_t3, %xmm_t2
    addsd %xmm_t2, %xmm_t1
    divsd %xmm_denom, %xmm_t1
    movsd %xmm_t1, 24(%r13)
    
    # F[4]
    movsd %xmm_SRt1, %xmm_t1
    mulsd -120(%rbp), %xmm_t1
    movsd %xmm14, %xmm_t2
    mulsd -168(%rbp), %xmm_t2
    subsd %xmm_t2, %xmm_t1
    movsd %xmm_SR_SL_prod, %xmm_t2
    movsd -72(%rbp), %xmm_t3
    subsd -24(%rbp), %xmm_t3
    mulsd %xmm_t3, %xmm_t2
    addsd %xmm_t2, %xmm_t1
    divsd %xmm_denom, %xmm_t1
    movsd %xmm_t1, 32(%r13)
    
    jmp .Lnext_f
    
.Lno_hybrid:
    comisd %xmm7, %xmm14             # SL >= 0?
    jle .Lcompute_qs
    # SL >= 0
    movsd -152(%rbp), %xmm_t1
    movsd %xmm_t1, 0(%r13)
    movsd -144(%rbp), %xmm_t1
    movsd %xmm_t1, 8(%r13)
    movsd -136(%rbp), %xmm_t1
    movsd %xmm_t1, 16(%r13)
    movsd -128(%rbp), %xmm_t1
    movsd %xmm_t1, 24(%r13)
    movsd -120(%rbp), %xmm_t1
    movsd %xmm_t1, 32(%r13)
    jmp .Lnext_f
    
.Lcompute_qs:
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd %xmm_SRt1, %xmm_nR
    subsd %xmm5, %xmm_nR             # nR = SR - uR
    movsd %xmm14, %xmm_nL
    subsd %xmm2, %xmm_nL             # nL = SL - uL
    
    # Numerator
    movsd %xmm4, %xmm_num
    mulsd %xmm5, %xmm_num            # rR*uR
    mulsd %xmm_nR, %xmm_num          # rR*uR*(SR-uR)
    movsd %xmm1, %xmm_t1
    mulsd %xmm2, %xmm_t1             # rL*uL
    mulsd %xmm_nL, %xmm_t1           # rL*uL*(SL-uL)
    subsd %xmm_t1, %xmm_num
    addsd %xmm3, %xmm_num            # + pL
    subsd %xmm6, %xmm_num            # - pR
    
    # Denominator
    movsd %xmm4, %xmm_denom2
    mulsd %xmm_nR, %xmm_denom2       # rR*(SR-uR)
    movsd %xmm1, %xmm_t1
    mulsd %xmm_nL, %xmm_t1           # rL*(SL-uL)
    subsd %xmm_t1, %xmm_denom2
    
    movsd %xmm_num, %xmm_qs
    divsd %xmm_denom2, %xmm_qs       # qs
    
    # dL = SL - qs, dR = SR - qs
    movsd %xmm14, %xmm_dL
    subsd %xmm_qs, %xmm_dL
    movsd %xmm_SRt1, %xmm_dR
    subsd %xmm_qs, %xmm_dR
    
    # ps = rL*nL*(qs-uL) + pL
    movsd %xmm1, %xmm_ps
    mulsd %xmm_nL, %xmm_ps           # rL*nL
    movsd %xmm_qs, %xmm_t1
    subsd %xmm2, %xmm_t1             # qs - uL
    mulsd %xmm_t1, %xmm_ps
    addsd %xmm3, %xmm_ps
    
    # Now check which region we're in
    comisd %xmm7, %xmm_qs            # qs >= 0?
    jge .Lqs_positive
    
    comisd %xmm7, %xmm_SRt1          # SR >= 0?
    jle .Lsr_negative
    
    # qs < 0 and SR >= 0
    # US[0] = UR[0]*nR/dR
    movsd -104(%rbp), %xmm_US0
    mulsd %xmm_nR, %xmm_US0
    divsd %xmm_dR, %xmm_US0
    movsd %xmm_US0, -248(%rbp)
    
    # US[1] = US[0]*qs
    movsd %xmm_US0, %xmm_t1
    mulsd %xmm_qs, %xmm_t1
    movsd %xmm_t1, -240(%rbp)
    
    # US[2] = UR[2]*nR/dR
    movsd -88(%rbp), %xmm_t1
    mulsd %xmm_nR, %xmm_t1
    divsd %xmm_dR, %xmm_t1
    movsd %xmm_t1, -232(%rbp)
    
    # US[3] = UR[3]*nR/dR
    movsd -80(%rbp), %xmm_t1
    mulsd %xmm_nR, %xmm_t1
    divsd %xmm_dR, %xmm_t1
    movsd %xmm_t1, -224(%rbp)
    
    # US[4] = UR[4]*nR/dR + (ps*qs - pR*uR)/dR
    movsd -72(%rbp), %xmm_t1
    mulsd %xmm_nR, %xmm_t1
    movsd %xmm_ps, %xmm_t2
    mulsd %xmm_qs, %xmm_t2
    movsd %xmm6, %xmm_t3
    mulsd %xmm5, %xmm_t3
    subsd %xmm_t3, %xmm_t2
    divsd %xmm_dR, %xmm_t2
    addsd %xmm_t2, %xmm_t1
    movsd %xmm_t1, -216(%rbp)
    
    # Compute F = FR + SR*(US - UR)
    movsd %xmm_SRt1, %xmm_SR_temp    # Save SR
    
    # F[0] = FR[0] + SR*(US[0] - UR[0])
    movsd -248(%rbp), %xmm_t1
    subsd -104(%rbp), %xmm_t1
    mulsd %xmm_SR_temp, %xmm_t1
    addsd -200(%rbp), %xmm_t1
    movsd %xmm_t1, 0(%r13)
    
    # F[1] = FR[1] + SR*(US[1] - UR[1])
    movsd -240(%rbp), %xmm_t1
    subsd -96(%rbp), %xmm_t1
    mulsd %xmm_SR_temp, %xmm_t1
    addsd -192(%rbp), %xmm_t1
    movsd %xmm_t1, 8(%r13)
    
    # F[2] = FR[2] + SR*(US[2] - UR[2])
    movsd -232(%rbp), %xmm_t1
    subsd -88(%rbp), %xmm_t1
    mulsd %xmm_SR_temp, %xmm_t1
    addsd -184(%rbp), %xmm_t1
    movsd %xmm_t1, 16(%r13)
    
    # F[3] = FR[3] + SR*(US[3] - UR[3])
    movsd -224(%rbp), %xmm_t1
    subsd -80(%rbp), %xmm_t1
    mulsd %xmm_SR_temp, %xmm_t1
    addsd -176(%rbp), %xmm_t1
    movsd %xmm_t1, 24(%r13)
    
    # F[4] = FR[4] + SR*(US[4] - UR[4])
    movsd -216(%rbp), %xmm_t1
    subsd -72(%rbp), %xmm_t1
    mulsd %xmm_SR_temp, %xmm_t1
    addsd -168(%rbp), %xmm_t1
    movsd %xmm_t1, 32(%r13)
    
    jmp .Lnext_f
    
.Lsr_negative:
    # SR < 0
    movsd -200(%rbp), %xmm_t1
    movsd %xmm_t1, 0(%r13)
    movsd -192(%rbp), %xmm_t1
    movsd %xmm_t1, 8(%r13)
    movsd -184(%rbp), %xmm_t1
    movsd %xmm_t1, 16(%r13)
    movsd -176(%rbp), %xmm_t1
    movsd %xmm_t1, 24(%r13)
    movsd -168(%rbp), %xmm_t1
    movsd %xmm_t1, 32(%r13)
    
    jmp .Lnext_f
    
.Lqs_positive:
    # qs >= 0
    # US[0] = UL[0]*nL/dL
    movsd -56(%rbp), %xmm_US0
    mulsd %xmm_nL, %xmm_US0
    divsd %xmm_dL, %xmm_US0
    movsd %xmm_US0, -248(%rbp)
    
    # US[1] = US[0]*qs
    movsd %xmm_US0, %xmm_t1
    mulsd %xmm_qs, %xmm_t1
    movsd %xmm_t1, -240(%rbp)
    
    # US[2] = UL[2]*nL/dL
    movsd -40(%rbp), %xmm_t1
    mulsd %xmm_nL, %xmm_t1
    divsd %xmm_dL, %xmm_t1
    movsd %xmm_t1, -232(%rbp)
    
    # US[3] = UL[3]*nL/dL
    movsd -32(%rbp), %xmm_t1
    mulsd %xmm_nL, %xmm_t1
    divsd %xmm_dL, %xmm_t1
    movsd %xmm_t1, -224(%rbp)
    
    # US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL
    movsd -24(%rbp), %xmm_t1
    mulsd %xmm_nL, %xmm_t1
    movsd %xmm_ps, %xmm_t2
    mulsd %xmm_qs, %xmm_t2
    movsd %xmm3, %xmm_t3
    mulsd %xmm2, %xmm_t3
    subsd %xmm_t3, %xmm_t2
    divsd %xmm_dL, %xmm_t2
    addsd %xmm_t2, %xmm_t1
    movsd %xmm_t1, -216(%rbp)
    
    # Compute F = FL + SL*(US - UL)
    movsd %xmm14, %xmm_SL_temp      # Save SL
    
    # F[0] = FL[0] + SL*(US[0] - UL[0])
    movsd -248(%rbp), %xmm_t1
    subsd -56(%rbp), %xmm_t1
    mulsd %xmm_SL_temp, %xmm_t1
    addsd -152(%rbp), %xmm_t1
    movsd %xmm_t1, 0(%r13)
    
    # F[1] = FL[1] + SL*(US[1] - UL[1])
    movsd -240(%rbp), %xmm_t1
    subsd -48(%rbp), %xmm_t1
    mulsd %xmm_SL_temp, %xmm_t1
    addsd -144(%rbp), %xmm_t1
    movsd %xmm_t1, 8(%r13)
    
    # F[2] = FL[2] + SL*(US[2] - UL[2])
    movsd -232(%rbp), %xmm_t1
    subsd -40(%rbp), %xmm_t1
    mulsd %xmm_SL_temp, %xmm_t1
    addsd -136(%rbp), %xmm_t1
    movsd %xmm_t1, 16(%r13)
    
    # F[3] = FL[3] + SL*(US[3] - UL[3])
    movsd -224(%rbp), %xmm_t1
    subsd -32(%rbp), %xmm_t1
    mulsd %xmm_SL_temp, %xmm_t1
    addsd -128(%rbp), %xmm_t1
    movsd %xmm_t1, 24(%r13)
    
    # F[4] = FL[4] + SL*(US[4] - UL[4])
    movsd -216(%rbp), %xmm_t1
    subsd -24(%rbp), %xmm_t1
    mulsd %xmm_SL_temp, %xmm_t1
    addsd -120(%rbp), %xmm_t1
    movsd %xmm_t1, 32(%r13)
    
.Lnext_f:
    inc %r10d
    jmp .Lloop_f
    
.Lloop_end:
    mov %rbp, %rsp
    pop %rbp
    ret

.section .data
.LC0: .double 0.5

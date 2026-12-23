.text
.globl spark_riemann

spark_riemann:
    push rbp
    mov %rsp, %rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub $320, %rsp
    
    # rdi = n, rsi = qm, rdx = qp, rcx = shock
    # r8 = hybrid, xmm0 = tiny, r9 = flux
    
    movsd %xmm0, -328(%rbp)  # Save tiny
    xor r10, r10             # f = 0
    
.face_loop:
    cmp r10, rdi
    jg .loop_end
    
    # L = qp + 7*f*8
    mov r10, rax
    imul $56, %rax
    lea (%rdx, %rax), r11
    
    # R = qm + 7*(f+1)*8
    mov r10, rax
    add $1, %rax
    imul $56, %rax
    lea (%rsi, %rax), r12
    
    # F = flux + 5*f*8
    mov r10, rax
    imul $40, %rax
    lea (%r9, %rax), r13
    
    # Load state variables
    movsd 0(%r11), %xmm1    # rL
    movsd 8(%r11), %xmm2    # uL
    movsd 32(%r11), %xmm3   # pL
    movsd 40(%r11), %xmm8   # gammaL
    movsd 48(%r11), %xmm9   # rhoeL
    
    movsd 0(%r12), %xmm4    # rR
    movsd 8(%r12), %xmm5    # uR
    movsd 32(%r12), %xmm6   # pR
    movsd 40(%r12), %xmm10  # gammaR
    movsd 48(%r12), %xmm11  # rhoeR
    
    movsd -328(%rbp), %xmm0  # tiny
    
    # Check tiny conditions
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm1
    jp .check_rR
    ja .check_rR
    ucomisd %xmm1, %xmm0
    jbe .check_rR
    jmp .zero_flux
    
.check_rR:
    ucomisd %xmm7, %xmm4
    jp .check_pL
    ja .check_pL
    ucomisd %xmm4, %xmm0
    jbe .check_pL
    jmp .zero_flux
    
.check_pL:
    ucomisd %xmm7, %xmm3
    jp .check_pR
    ja .check_pR
    ucomisd %xmm3, %xmm0
    jbe .check_pR
    jmp .zero_flux
    
.check_pR:
    ucomisd %xmm7, %xmm6
    jp .compute_flux
    ja .compute_flux
    ucomisd %xmm6, %xmm0
    jbe .compute_flux
    jmp .zero_flux
    
.zero_flux:
    xorpd %xmm7, %xmm7
    movsd %xmm7, 0(%r13)
    movsd %xmm7, 8(%r13)
    movsd %xmm7, 16(%r13)
    movsd %xmm7, 24(%r13)
    movsd %xmm7, 32(%r13)
    jmp .next_face
    
.compute_flux:
    # cL = sqrt(gammaL * pL / rL)
    movsd %xmm8, %xmm12
    mulsd %xmm3, %xmm12
    divsd %xmm1, %xmm12
    sqrtsd %xmm12, %xmm12
    
    # cR = sqrt(gammaR * pR / rR)
    movsd %xmm10, %xmm13
    mulsd %xmm6, %xmm13
    divsd %xmm4, %xmm13
    sqrtsd %xmm13, %xmm13
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm14
    subsd %xmm12, %xmm14
    movsd %xmm5, %xmm15
    subsd %xmm13, %xmm15
    cmpsd %xmm14, %xmm15
    movsd %xmm14, %xmm7
    jle .keep_SL
    movsd %xmm15, %xmm7
.keep_SL:
    movsd %xmm7, -248(%rbp)   # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm14
    addsd %xmm12, %xmm14
    movsd %xmm5, %xmm15
    addsd %xmm13, %xmm15
    cmpsd %xmm14, %xmm15
    movsd %xmm14, %xmm7
    jle .keep_SR
    movsd %xmm15, %xmm7
.keep_SR:
    movsd %xmm7, -240(%rbp)   # SR
    
    # Calculate u2L and u2R
    movsd 8(%r11), %xmm14
    mulsd %xmm14, %xmm14
    movsd 16(%r11), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movsd 24(%r11), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14     # u2L in xmm14
    
    movsd 8(%r12), %xmm15
    mulsd %xmm15, %xmm15
    movsd 16(%r12), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm15
    movsd 24(%r12), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm15     # u2R in xmm15
    
    # Build UL array
    movsd %xmm1, -232(%rbp)  # UL[0] = rL
    movsd 8(%r11), %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, -224(%rbp)  # UL[1]
    movsd 16(%r11), %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, -216(%rbp)  # UL[2]
    movsd 24(%r11), %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, -208(%rbp)  # UL[3]
    movsd $0.5, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm14, %xmm12
    addsd %xmm9, %xmm12
    movsd %xmm12, -200(%rbp)  # UL[4]
    
    # Build UR array
    movsd %xmm4, -192(%rbp)   # UR[0]
    movsd 8(%r12), %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -184(%rbp)  # UR[1]
    movsd 16(%r12), %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -176(%rbp)  # UR[2]
    movsd 24(%r12), %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -168(%rbp)  # UR[3]
    movsd $0.5, %xmm12
    mulsd %xmm4, %xmm12
    mulsd %xmm15, %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, -160(%rbp)  # UR[4]
    
    # Build FL array
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, -152(%rbp)  # FL[0] = rL*uL
    
    movsd %xmm12, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm3, %xmm13
    movsd %xmm13, -144(%rbp)  # FL[1]
    
    movsd %xmm12, %xmm13
    mulsd 16(%r11), %xmm13
    movsd %xmm13, -136(%rbp)  # FL[2]
    
    movsd %xmm12, %xmm13
    mulsd 24(%r11), %xmm13
    movsd %xmm13, -128(%rbp)  # FL[3]
    
    movsd -200(%rbp), %xmm13
    addsd %xmm3, %xmm13
    mulsd %xmm2, %xmm13
    movsd %xmm13, -120(%rbp)  # FL[4]
    
    # Build FR array
    movsd %xmm4, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm12, -112(%rbp)  # FR[0]
    
    movsd %xmm12, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm6, %xmm13
    movsd %xmm13, -104(%rbp)  # FR[1]
    
    movsd %xmm12, %xmm13
    mulsd 16(%r12), %xmm13
    movsd %xmm13, -96(%rbp)   # FR[2]
    
    movsd %xmm12, %xmm13
    mulsd 24(%r12), %xmm13
    movsd %xmm13, -88(%rbp)   # FR[3]
    
    movsd -160(%rbp), %xmm13
    addsd %xmm6, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, -80(%rbp)   # FR[4]
    
    # Check hybrid flag
    cmp $0, %r8
    je .no_hybrid
    
    # Check shock[f] || shock[f+1]
    mov (%rcx, %r10, 8), %rax
    cmp $0, %rax
    jne .hybrid_shock
    mov (%rcx, %r10, 8), %rax
    add $8, %rcx
    mov (%rcx, %rax), %rax
    sub $8, %rcx
    cmp $0, %rax
    je .no_hybrid
    
.hybrid_shock:
    movsd -248(%rbp), %xmm7   # SL
    xorpd %xmm12, %xmm12
    cmpsd %xmm7, %xmm12
    ja .hybrid_sl_positive
    
    # SL > 0: use FL
    movsd -152(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    movsd -144(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    movsd -136(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    movsd -128(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    movsd -120(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    jmp .next_face
    
.hybrid_sl_positive:
    movsd -240(%rbp), %xmm7   # SR
    xorpd %xmm12, %xmm12
    cmpsd %xmm12, %xmm7
    jbe .hybrid_sr_not_positive
    
    # SR < 0: use FR
    movsd -112(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    movsd -104(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    movsd -96(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    movsd -88(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    movsd -80(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    jmp .next_face
    
.hybrid_sr_not_positive:
    # Use HLLC formula for each component
    movsd -240(%rbp), %xmm8   # SR
    movsd -248(%rbp), %xmm9   # SL
    subsd %xmm9, %xmm8        # SR - SL
    
    # Compute flux for each component v
    xor rbx, rbx              # v = 0
.hybrid_loop:
    cmp $5, %rbx
    je .next_face
    
    # F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    mov $-152, %rax
    add %rbx, %rax
    add $8, %rax
    movsd (%rbp, %rax), %xmm7  # FL[v]
    movsd -240(%rbp), %xmm10
    mulsd %xmm7, %xmm10
    
    mov $-112, %rax
    add %rbx, %rax
    add $8, %rax
    movsd (%rbp, %rax), %xmm7  # FR[v]
    movsd -248(%rbp), %xmm11
    mulsd %xmm7, %xmm11
    
    subsd %xmm11, %xmm10
    
    mov $-192, %rax
    add %rbx, %rax
    add $8, %rax
    movsd (%rbp, %rax), %xmm11 # UR[v]
    
    mov $-232, %rax
    add %rbx, %rax
    add $8, %rax
    movsd (%rbp, %rax), %xmm12 # UL[v]
    
    subsd %xmm12, %xmm11
    
    movsd -240(%rbp), %xmm12
    movsd -248(%rbp), %xmm13
    mulsd %xmm12, %xmm13
    mulsd %xmm11, %xmm13
    
    addsd %xmm13, %xmm10
    divsd %xmm8, %xmm10
    
    mov %rbx, %rax
    imul $8, %rax
    movsd %xmm10, (%r13, %rax)
    
    inc %rbx
    jmp .hybrid_loop
    
.no_hybrid:
    movsd -248(%rbp), %xmm7   # SL
    xorpd %xmm12, %xmm12
    cmpsd %xmm7, %xmm12
    ja .sl_positive
    
    # SL >= 0: use FL
    movsd -152(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    movsd -144(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    movsd -136(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    movsd -128(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    movsd -120(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    jmp .next_face
    
.sl_positive:
    # Compute qs and other intermediate values
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd -240(%rbp), %xmm12  # SR
    subsd %xmm5, %xmm12       # SR - uR
    
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm12, %xmm13      # rR*uR*(SR-uR)
    
    movsd -248(%rbp), %xmm11  # SL
    movsd %xmm11, %xmm14
    subsd %xmm2, %xmm14       # SL - uL
    
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm14, %xmm15      # rL*uL*(SL-uL)
    
    subsd %xmm15, %xmm13      # rR*uR*(SR-uR) - rL*uL*(SL-uL)
    addsd %xmm3, %xmm13       # + pL
    subsd %xmm6, %xmm13       # - pR
    
    # Denominator
    movsd %xmm4, %xmm15
    movsd -240(%rbp), %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm11, %xmm15      # rR*(SR-uR)
    
    movsd %xmm1, %xmm11
    movsd -248(%rbp), %xmm14
    subsd %xmm2, %xmm14       # SL - uL
    mulsd %xmm14, %xmm11      # rL*(SL-uL)
    
    subsd %xmm11, %xmm15      # Denominator
    movsd %xmm13, %xmm12
    divsd %xmm15, %xmm12      # qs
    movsd %xmm12, -72(%rbp)
    
    # ps = rL * (SL - uL) * (qs - uL) + pL
    movsd -248(%rbp), %xmm13
    subsd %xmm2, %xmm13       # SL - uL
    movsd %xmm1, %xmm14
    mulsd %xmm13, %xmm14
    
    movsd -72(%rbp), %xmm15
    subsd %xmm2, %xmm15       # qs - uL
    mulsd %xmm15, %xmm14
    addsd %xmm3, %xmm14       # + pL
    movsd %xmm14, -64(%rbp)   # ps
    
    # nL = SL - uL, dL = SL - qs
    movsd -248(%rbp), %xmm13
    subsd %xmm2, %xmm13
    movsd %xmm13, -56(%rbp)   # nL
    
    movsd -248(%rbp), %xmm13
    subsd -72(%rbp), %xmm13
    movsd %xmm13, -48(%rbp)   # dL
    
    # nR = SR - uR, dR = SR - qs
    movsd -240(%rbp), %xmm13
    subsd %xmm5, %xmm13
    movsd %xmm13, -40(%rbp)   # nR
    
    movsd -240(%rbp), %xmm13
    subsd -72(%rbp), %xmm13
    movsd %xmm13, -32(%rbp)   # dR
    
    # Check qs >= 0
    xorpd %xmm13, %xmm13
    movsd -72(%rbp), %xmm14
    cmpsd %xmm13, %xmm14
    jbe .qs_negative
    
    # qs >= 0: use left state
    movsd -232(%rbp), %xmm11  # UL[0]
    movsd -56(%rbp), %xmm12   # nL
    movsd -48(%rbp), %xmm13   # dL
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd %xmm11, -24(%rbp)   # US[0]
    
    movsd -24(%rbp), %xmm11
    movsd -72(%rbp), %xmm12   # qs
    mulsd %xmm12, %xmm11
    movsd %xmm11, -16(%rbp)   # US[1] = US[0]*qs
    
    movsd -216(%rbp), %xmm11
    movsd -56(%rbp), %xmm12
    movsd -48(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd %xmm11, -8(%rbp)    # US[2]
    
    # Compute F using left state
    movsd -248(%rbp), %xmm7   # S = SL
    
    # F[0] = FL[0] + SL * (US[0] - UL[0])
    movsd -152(%rbp), %xmm10
    movsd -24(%rbp), %xmm11
    subsd -232(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 0(%r13)
    
    # F[1] = FL[1] + SL * (US[1] - UL[1])
    movsd -144(%rbp), %xmm10
    movsd -16(%rbp), %xmm11
    subsd -224(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 8(%r13)
    
    # F[2] = FL[2] + SL * (US[2] - UL[2])
    movsd -136(%rbp), %xmm10
    movsd -8(%rbp), %xmm11
    subsd -216(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 16(%r13)
    
    # For US[3] and US[4] in left state case (similar pattern)
    movsd -208(%rbp), %xmm11
    movsd -56(%rbp), %xmm12
    movsd -48(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11      # US[3]
    
    movsd -136(%rbp), %xmm10
    movsd %xmm11, %xmm12
    subsd -208(%rbp), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10
    movsd %xmm10, 24(%r13)
    
    # US[4] calculation
    movsd -200(%rbp), %xmm11
    movsd -56(%rbp), %xmm12
    movsd -48(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd -64(%rbp), %xmm12
    movsd -72(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm3, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    subsd %xmm14, %xmm12
    movsd -48(%rbp), %xmm14
    divsd %xmm14, %xmm12
    addsd %xmm12, %xmm11      # US[4]
    
    movsd -120(%rbp), %xmm10
    movsd %xmm11, %xmm12
    subsd -200(%rbp), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10
    movsd %xmm10, 32(%r13)
    jmp .next_face
    
.qs_negative:
    # Check if SR >= 0
    xorpd %xmm13, %xmm13
    movsd -240(%rbp), %xmm14
    cmpsd %xmm13, %xmm14
    jbe .sr_negative
    
    # SR >= 0: use right state
    movsd -192(%rbp), %xmm11  # UR[0]
    movsd -40(%rbp), %xmm12   # nR
    movsd -32(%rbp), %xmm13   # dR
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd %xmm11, -24(%rbp)   # US[0]
    
    movsd -24(%rbp), %xmm11
    movsd -72(%rbp), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -16(%rbp)   # US[1] = US[0]*qs
    
    movsd -176(%rbp), %xmm11
    movsd -40(%rbp), %xmm12
    movsd -32(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd %xmm11, -8(%rbp)    # US[2]
    
    movsd -240(%rbp), %xmm7   # S = SR
    
    # F[0] = FR[0] + SR * (US[0] - UR[0])
    movsd -112(%rbp), %xmm10
    movsd -24(%rbp), %xmm11
    subsd -192(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 0(%r13)
    
    # F[1]
    movsd -104(%rbp), %xmm10
    movsd -16(%rbp), %xmm11
    subsd -184(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 8(%r13)
    
    # F[2]
    movsd -96(%rbp), %xmm10
    movsd -8(%rbp), %xmm11
    subsd -176(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 16(%r13)
    
    # F[3]
    movsd -168(%rbp), %xmm11
    movsd -40(%rbp), %xmm12
    movsd -32(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11      # US[3]
    
    movsd -88(%rbp), %xmm10
    movsd %xmm11, %xmm12
    subsd -168(%rbp), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10
    movsd %xmm10, 24(%r13)
    
    # F[4]
    movsd -160(%rbp), %xmm11
    movsd -40(%rbp), %xmm12
    movsd -32(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11      # US[4]
    
    movsd -64(%rbp), %xmm12
    movsd -72(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm6, %xmm14
    movsd %xmm5, %xmm15
    mulsd %xmm15, %xmm14
    subsd %xmm14, %xmm12
    movsd -32(%rbp), %xmm14
    divsd %xmm14, %xmm12
    addsd %xmm12, %xmm11
    
    movsd -80(%rbp), %xmm10
    movsd %xmm11, %xmm12
    subsd -160(%rbp), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10
    movsd %xmm10, 32(%r13)
    jmp .next_face
    
.sr_negative:
    # SR < 0: use FR
    movsd -112(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    movsd -104(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    movsd -96(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    movsd -88(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    movsd -80(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    
.next_face:
    inc r10
    jmp .face_loop
    
.loop_end:
    add $320, %rsp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

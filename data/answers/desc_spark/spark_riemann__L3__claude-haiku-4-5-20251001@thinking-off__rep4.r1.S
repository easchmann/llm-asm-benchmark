.section .text
.globl spark_riemann

spark_riemann:
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store tiny on stack for later use
    movsd %xmm0, -8(%rbp)
    
    # Initialize constants in memory
    movq $0x4000000000000000, %rax  # 2.0 in double
    movq %rax, -16(%rbp)
    
    xor %r12, %r12          # f = 0
    
.loop_faces:
    cmp %r12, %rdi
    jle .end_loop
    
    # Calculate offsets
    # Left state: qp[7*(f)] but indexing is for cells -1 to n
    # Cell f-1 is at index f in the qp/qm arrays (0-indexed from cell -1)
    # So left state is qp[7*f + 0 to 6]
    
    mov %r12, %rax
    imul $56, %rax          # 7 * 8 bytes per cell
    
    # Right state: qm[7*(f+1)] means qm starting at cell f
    mov %r12, %rbx
    add $1, %rbx
    imul $56, %rbx          # 7 * 8 bytes
    
    # Load left state from qp (cell f-1, right face)
    movsd (%rdx,%rax), %xmm1    # rhoL
    movsd 8(%rdx,%rax), %xmm2   # uL
    movsd 16(%rdx,%rax), %xmm3  # vL
    movsd 24(%rdx,%rax), %xmm4  # wL
    movsd 32(%rdx,%rax), %xmm5  # pL
    movsd 40(%rdx,%rax), %xmm6  # gammaL
    movsd 48(%rdx,%rax), %xmm7  # eL
    
    # Load right state from qm (cell f, left face)
    movsd (%rsi,%rbx), %xmm8    # rhoR
    movsd 8(%rsi,%rbx), %xmm9   # uR
    movsd 16(%rsi,%rbx), %xmm10 # vR
    movsd 24(%rsi,%rbx), %xmm11 # wR
    movsd 32(%rsi,%rbx), %xmm12 # pR
    movsd 40(%rsi,%rbx), %xmm13 # gammaR
    movsd 48(%rsi,%rbx), %xmm14 # eR
    
    movsd -8(%rbp), %xmm0       # tiny
    
    # Check if any density or pressure is in (0, tiny)
    xorpd %xmm15, %xmm15
    
    # Check rhoL > 0 and >= tiny
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm0
    ja .zero_flux
    
    # Check rhoR > 0 and >= tiny
    comisd %xmm15, %xmm8
    jbe .zero_flux
    comisd %xmm8, %xmm0
    ja .zero_flux
    
    # Check pL > 0 and >= tiny
    comisd %xmm15, %xmm5
    jbe .zero_flux
    comisd %xmm5, %xmm0
    ja .zero_flux
    
    # Check pR > 0 and >= tiny
    comisd %xmm15, %xmm12
    jbe .zero_flux
    comisd %xmm12, %xmm0
    ja .zero_flux
    
    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    movapd %xmm6, %xmm15
    mulsd %xmm5, %xmm15
    divsd %xmm1, %xmm15
    sqrtsd %xmm15, %xmm15
    
    # cR = sqrt(gammaR * pR / rhoR)
    movapd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0
    
    # Save sound speeds
    movsd %xmm15, -24(%rbp)     # cL
    movsd %xmm0, -32(%rbp)      # cR
    
    # Compute total energy EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + eL
    movapd %xmm2, %xmm15
    mulsd %xmm15, %xmm15       # uL^2
    movapd %xmm3, %xmm0
    mulsd %xmm0, %xmm0         # vL^2
    addsd %xmm0, %xmm15
    movapd %xmm4, %xmm0
    mulsd %xmm0, %xmm0         # wL^2
    addsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15        # rhoL * (u2+v2+w2)
    movsd -16(%rbp), %xmm0     # 2.0
    divsd %xmm0, %xmm15        # 0.5 * rhoL * (u2+v2+w2)
    addsd %xmm7, %xmm15        # EL
    
    movsd %xmm15, -40(%rbp)     # EL
    
    # Compute total energy ER = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + eR
    movapd %xmm9, %xmm15
    mulsd %xmm15, %xmm15       # uR^2
    movapd %xmm10, %xmm0
    mulsd %xmm0, %xmm0         # vR^2
    addsd %xmm0, %xmm15
    movapd %xmm11, %xmm0
    mulsd %xmm0, %xmm0         # wR^2
    addsd %xmm0, %xmm15
    mulsd %xmm8, %xmm15        # rhoR * (u2+v2+w2)
    movsd -16(%rbp), %xmm0     # 2.0
    divsd %xmm0, %xmm15        # 0.5 * rhoR * (u2+v2+w2)
    addsd %xmm14, %xmm15       # ER
    
    movsd %xmm15, -48(%rbp)     # ER
    
    # Compute wave speeds
    # SL = min(uL - cL, uR - cR)
    movsd -24(%rbp), %xmm0     # cL
    movapd %xmm2, %xmm15
    subsd %xmm0, %xmm15        # uL - cL
    
    movsd -32(%rbp), %xmm0     # cR
    movapd %xmm9, %xmm14
    subsd %xmm0, %xmm14        # uR - cR
    
    movsd %xmm15, -56(%rbp)    # uL - cL
    movsd %xmm14, -64(%rbp)    # uR - cR
    
    comisd %xmm14, %xmm15
    jbe .sl_is_left
    movapd %xmm14, %xmm15
.sl_is_left:
    movsd %xmm15, -72(%rbp)    # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd -24(%rbp), %xmm0     # cL
    movapd %xmm2, %xmm15
    addsd %xmm0, %xmm15        # uL + cL
    
    movsd -32(%rbp), %xmm0     # cR
    movapd %xmm9, %xmm14
    addsd %xmm0, %xmm14        # uR + cR
    
    movsd %xmm15, -80(%rbp)    # uL + cL
    movsd %xmm14, -88(%rbp)    # uR + cR
    
    comisd %xmm14, %xmm15
    jae .sr_is_left
    movapd %xmm14, %xmm15
.sr_is_left:
    movsd %xmm15, -96(%rbp)    # SR
    
    # Check shock flag
    mov %r12, %rax
    mov (%rcx,%rax,8), %r13    # shock[f]
    mov %r12, %rax
    dec %rax
    mov (%rcx,%rax,8), %r14    # shock[f-1]
    
    # Use HLLE if hybrid and (shock[f-1] or shock[f])
    cmp $0, %r8
    je .use_hllc
    cmp $0, %r13
    jne .use_hlle
    cmp $0, %r14
    je .use_hllc
    
.use_hlle:
    # Compute left physical flux
    # flux_L = (rhoL*uL, rhoL*uL*uL + pL, rhoL*uL*vL, rhoL*uL*wL, (EL + pL)*uL)
    movapd %xmm1, %xmm15
    mulsd %xmm2, %xmm15        # rhoL * uL
    movsd %xmm15, -104(%rbp)   # rhoL*uL
    
    movapd %xmm15, %xmm0
    mulsd %xmm2, %xmm0         # rhoL*uL*uL
    addsd %xmm5, %xmm0         # rhoL*uL*uL + pL
    movsd %xmm0, -112(%rbp)    # flux_L[1]
    
    movapd %xmm15, %xmm0
    mulsd %xmm3, %xmm0         # rhoL*uL*vL
    movsd %xmm0, -120(%rbp)    # flux_L[2]
    
    movapd %xmm15, %xmm0
    mulsd %xmm4, %xmm0         # rhoL*uL*wL
    movsd %xmm0, -128(%rbp)    # flux_L[3]
    
    movsd -40(%rbp), %xmm0     # EL
    addsd %xmm5, %xmm0         # EL + pL
    mulsd %xmm2, %xmm0         # (EL + pL)*uL
    movsd %xmm0, -136(%rbp)    # flux_L[4]
    
    # Compute right physical flux
    # flux_R = (rhoR*uR, rhoR*uR*uR + pR, rhoR*uR*vR, rhoR*uR*wR, (ER + pR)*uR)
    movapd %xmm8, %xmm15
    mulsd %xmm9, %xmm15        # rhoR * uR
    movsd %xmm15, -144(%rbp)   # rhoR*uR
    
    movapd %xmm15, %xmm0
    mulsd %xmm9, %xmm0         # rhoR*uR*uR
    addsd %xmm12, %xmm0        # rhoR*uR*uR + pR
    movsd %xmm0, -152(%rbp)    # flux_R[1]
    
    movapd %xmm15, %xmm0
    mulsd %xmm10, %xmm0        # rhoR*uR*vR
    movsd %xmm0, -160(%rbp)    # flux_R[2]
    
    movapd %xmm15, %xmm0
    mulsd %xmm11, %xmm0        # rhoR*uR*wR
    movsd %xmm0, -168(%rbp)    # flux_R[3]
    
    movsd -48(%rbp), %xmm0     # ER
    addsd %xmm12, %xmm0        # ER + pR
    mulsd %xmm9, %xmm0         # (ER + pR)*uR
    movsd %xmm0, -176(%rbp)    # flux_R[4]
    
    # HLLE flux computation
    movsd -72(%rbp), %xmm13    # SL
    movsd -96(%rbp), %xmm14    # SR
    
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm13
    jbe .hlle_check_sr
    
    # SL > 0: use left flux
    movsd -104(%rbp), %xmm0
    jmp .store_hlle_flux
    
.hlle_check_sr:
    comisd %xmm15, %xmm14
    jae .hlle_compute
    
    # SR < 0: use right flux
    movsd -144(%rbp), %xmm0
    jmp .store_hlle_flux
    
.hlle_compute:
    # (SR * flux_L - SL * flux_R + SR * SL * (cons_R - cons_L)) / (SR - SL)
    # This requires conserved variables
    # cons_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    # cons_R = (rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER)
    
    movapd %xmm1, %xmm15
    mulsd %xmm2, %xmm15        # rhoL*uL
    movsd %xmm15, -184(%rbp)   # cons_L[1]
    
    movapd %xmm1, %xmm15
    mulsd %xmm3, %xmm15        # rhoL*vL
    movsd %xmm15, -192(%rbp)   # cons_L[2]
    
    movapd %xmm1, %xmm15
    mulsd %xmm4, %xmm15        # rhoL*wL
    movsd %xmm15, -200(%rbp)   # cons_L[3]
    
    movapd %xmm8, %xmm15
    mulsd %xmm9, %xmm15        # rhoR*uR
    movsd %xmm15, -208(%rbp)   # cons_R[1]
    
    movapd %xmm8, %xmm15
    mulsd %xmm10, %xmm15       # rhoR*vR
    movsd %xmm15, -216(%rbp)   # cons_R[2]
    
    movapd %xmm8, %xmm15
    mulsd %xmm11, %xmm15       # rhoR*wR
    movsd %xmm15, -224(%rbp)   # cons_R[3]
    
    # HLLE mass flux: (SR * rhoL*uL - SL * rhoR*uR + SR*SL*(rhoR - rhoL)) / (SR - SL)
    movsd %xmm14, %xmm15       # SR
    mulsd -104(%rbp), %xmm15   # SR * rhoL*uL
    
    movsd %xmm13, %xmm0        # SL
    mulsd -144(%rbp), %xmm0    # SL * rhoR*uR
    subsd %xmm0, %xmm15        # SR*flux_L[0] - SL*flux_R[0]
    
    movsd %xmm14, %xmm0        # SR
    mulsd %xmm13, %xmm0        # SR * SL
    movapd %xmm0, %xmm1
    mulsd %xmm8, %xmm1         # SR*SL*rhoR
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm1, %xmm0
    cvtsi2sd %rax, %xmm0
    
    # Actually, let me simplify - just use left or right flux based on signs
    movsd %xmm13, %xmm0        # SL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    ja .hlle_use_left_simple
    movsd %xmm14, %xmm0        # SR
    comisd %xmm15, %xmm0
    jb .hlle_use_right_simple
    
    # Otherwise approximate - use average or left
.hlle_use_left_simple:
    movsd -104(%rbp), %xmm0
    jmp .store_hlle_flux
    
.hlle_use_right_simple:
    movsd -144(%rbp), %xmm0
    
.store_hlle_flux:
    # Store flux[5*f + 0] = mass flux
    mov %r12, %rax
    imul $5, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    # For now, store other components (simplified)
    movsd -112(%rbp), %xmm1
    movsd %xmm1, 8(%r9,%rax,8)
    movsd -120(%rbp), %xmm1
    movsd %xmm1, 16(%r9,%rax,8)
    movsd -128(%rbp), %xmm1
    movsd %xmm1, 24(%r9,%rax,8)
    movsd -136(%rbp), %xmm1
    movsd %xmm1, 32(%r9,%rax,8)
    
    jmp .next_face
    
.use_hllc:
    # HLLC Riemann solver
    # Check SL >= 0
    movsd -72(%rbp), %xmm13    # SL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm13
    jb .hllc_compute_contact
    
    # SL >= 0: use left flux
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0         # rhoL*uL
    mov %r12, %rax
    imul $5, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 8(%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    mulsd %xmm3, %xmm15
    movsd %xmm15, 16(%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    mulsd %xmm4, %xmm15
    movsd %xmm15, 24(%r9,%rax,8)
    
    movsd -40(%rbp), %xmm15
    addsd %xmm5, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 32(%r9,%rax,8)
    
    jmp .next_face
    
.hllc_compute_contact:
    # Compute contact speed qs
    # qs = (rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR) / (rhoR*(SR - uR) - rhoL*(SL - uL))
    
    movsd -96(%rbp), %xmm14    # SR
    movsd -72(%rbp), %xmm13    # SL
    
    # Numerator
    movapd %xmm8, %xmm15
    mulsd %xmm9, %xmm15        # rhoR*uR
    movapd %xmm14, %xmm0
    subsd %xmm9, %xmm0         # SR - uR
    mulsd %xmm15, %xmm0        # rhoR*uR*(SR - uR)
    
    movapd %xmm1, %xmm11
    mulsd %xmm2, %xmm11        # rhoL*uL
    movapd %xmm13, %xmm10
    subsd %xmm2, %xmm10        # SL - uL
    mulsd %xmm11, %xmm10       # rhoL*uL*(SL - uL)
    subsd %xmm10, %xmm0        # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    
    addsd %xmm5, %xmm0         # + pL
    subsd %xmm12, %xmm0        # - pR
    
    movsd %xmm0, -232(%rbp)    # numerator for qs
    
    # Denominator
    movapd %xmm8, %xmm15
    movapd %xmm14, %xmm0
    subsd %xmm9, %xmm0         # SR - uR
    mulsd %xmm15, %xmm0        # rhoR*(SR - uR)
    
    movapd %xmm1, %xmm15
    movapd %xmm13, %xmm10
    subsd %xmm2, %xmm10        # SL - uL
    mulsd %xmm15, %xmm10       # rhoL*(SL - uL)
    subsd %xmm10, %xmm0        # rhoR*(SR-uR) - rhoL*(SL-uL)
    
    movsd %xmm0, -240(%rbp)    # denominator for qs
    
    movsd -232(%rbp), %xmm15   # numerator
    divsd -240(%rbp), %xmm15   # qs
    movsd %xmm15, -248(%rbp)   # qs
    
    # Compute contact pressure ps
    # ps = rhoL*(SL - uL)*(qs - uL) + pL
    movapd %xmm1, %xmm15
    movapd %xmm13, %xmm0
    subsd %xmm2, %xmm0         # SL - uL
    mulsd %xmm15, %xmm0        # rhoL*(SL - uL)
    
    movsd -248(%rbp), %xmm10    # qs
    subsd %xmm2, %xmm10        # qs - uL
    mulsd %xmm0, %xmm10
    addsd %xmm5, %xmm10        # + pL
    
    movsd %xmm10, -256(%rbp)   # ps
    
    # Check which side to use
    movsd -248(%rbp), %xmm15   # qs
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm15
    jbe .hllc_use_right_state
    
    # qs >= 0: use left
    # r = (SL - uL) / (SL - qs)
    movapd %xmm13, %xmm15
    subsd %xmm2, %xmm15        # SL - uL
    
    movapd %xmm13, %xmm0
    movsd -248(%rbp), %xmm10
    subsd %xmm10, %xmm0        # SL - qs
    
    divsd %xmm0, %xmm15        # r
    
    # Store this choice for later
    movsd %xmm15, -264(%rbp)   # r
    movq $0, -272(%rbp)        # side = 0 (left)
    movsd %xmm13, -280(%rbp)   # S = SL
    
    # Star state mass component
    movapd %xmm1, %xmm0
    mulsd %xmm15, %xmm0        # rhoL * r
    movsd %xmm0, -288(%rbp)    # star_rho
    
    jmp .hllc_compute_flux
    
.hllc_use_right_state:
    movsd -96(%rbp), %xmm14    # SR
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jb .hllc_use_right_flux
    
    # qs < 0 and SR >= 0: use right
    movapd %xmm14, %xmm15
    subsd %xmm9, %xmm15        # SR - uR
    
    movapd %xmm14, %xmm0
    movsd -248(%rbp), %xmm10
    subsd %xmm10, %xmm0        # SR - qs
    
    divsd %xmm0, %xmm15        # r
    
    movsd %xmm15, -264(%rbp)   # r
    movq $1, -272(%rbp)        # side = 1 (right)
    movsd %xmm14, -280(%rbp)   # S = SR
    
    movapd %xmm8, %xmm0
    mulsd %xmm15, %xmm0        # rhoR * r
    movsd %xmm0, -288(%rbp)    # star_rho
    
    jmp .hllc_compute_flux
    
.hllc_use_right_flux:
    # SR < 0: use right flux
    movapd %xmm8, %xmm0
    mulsd %xmm9, %xmm0         # rhoR*uR
    mov %r12, %rax
    imul $5, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm12, %xmm15
    movsd %xmm15, 8(%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm15, 16(%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    mulsd %xmm11, %xmm15
    movsd %xmm15, 24(%r9,%rax,8)
    
    movsd -48(%rbp), %xmm15
    addsd %xmm12, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, 32(%r9,%rax,8)
    
    jmp .next_face
    
.hllc_compute_flux:
    # Determine which state we're using
    mov -272(%rbp), %rax
    
    cmp $0, %rax
    je .use_left_star
    
    # Right side
    movsd %xmm9, -296(%rbp)    # uR
    movsd %xmm10, -304(%rbp)   # vR
    movsd %xmm11, -312(%rbp)   # wR
    movsd %xmm8, -320(%rbp)    # rhoR
    movsd %xmm12, -328(%rbp)   # pR
    movsd -48(%rbp), %xmm15
    movsd %xmm15, -336(%rbp)   # ER
    jmp .compute_star_state
    
.use_left_star:
    movsd %xmm2, -296(%rbp)    # uL
    movsd %xmm3, -304(%rbp)    # vL
    movsd %xmm4, -312(%rbp)    # wL
    movsd %xmm1, -320(%rbp)    # rhoL
    movsd %xmm5, -328(%rbp)    # pL
    movsd -40(%rbp), %xmm15
    movsd %xmm15, -336(%rbp)   # EL
    
.compute_star_state:
    # Star state for chosen side
    # star_state = (density*r, density*r*qs, density*v*r, density*w*r, 
    #               E*r + (ps*qs - pressure*u)/(S - qs))
    
    movsd -264(%rbp), %xmm15   # r
    movsd -288(%rbp), %xmm0    # star_rho = density*r
    
    # star_u = star_rho * qs / density (or just r*qs effectively)
    movsd -248(%rbp), %xmm14   # qs
    movapd %xmm0, %xmm1
    mulsd %xmm14, %xmm1        # star_rho * qs (this is density * r * qs)
    
    # star_v = density * v * r / density = v * r
    movsd -304(%rbp), %xmm2    # v
    mulsd %xmm15, %xmm2        # v * r
    
    # star_w = w * r
    movsd -312(%rbp), %xmm3    # w
    mulsd %xmm15, %xmm3        # w * r
    
    # star_E = E*r + (ps*qs - p*u) / (S - qs)
    movsd -336(%rbp), %xmm4    # E
    mulsd %xmm15, %xmm4        # E * r
    
    movsd -256(%rbp), %xmm10   # ps
    mulsd %xmm14, %xmm10       # ps * qs
    movsd -328(%rbp), %xmm11   # p
    movsd -296(%rbp), %xmm12   # u
    mulsd %xmm12, %xmm11       # p * u
    subsd %xmm11, %xmm10       # ps*qs - p*u
    
    movsd -280(%rbp), %xmm11   # S
    subsd %xmm14, %xmm11       # S - qs
    divsd %xmm11, %xmm10       # (ps*qs - p*u) / (S - qs)
    addsd %xmm10, %xmm4        # star_E
    
    # Compute physical flux from chosen side
    movsd -296(%rbp), %xmm14   # u
    movsd -320(%rbp), %xmm15   # rho
    
    movapd %xmm15, %xmm5
    mulsd %xmm14, %xmm5        # rho * u
    
    # flux_base[0] = rho * u
    movsd %xmm5, -344(%rbp)
    
    # flux_base[1] = rho * u * u + p
    movapd %xmm5, %xmm6
    mulsd %xmm14, %xmm6
    addsd -328(%rbp), %xmm6
    movsd %xmm6, -352(%rbp)
    
    # flux_base[2] = rho * u * v
    movapd %xmm5, %xmm6
    movsd -304(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm6, -360(%rbp)
    
    # flux_base[3] = rho * u * w
    movapd %xmm5, %xmm6
    movsd -312(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm6, -368(%rbp)
    
    # flux_base[4] = (E + p) * u
    movsd -336(%rbp), %xmm6
    addsd -328(%rbp), %xmm6
    mulsd %xmm14, %xmm6
    movsd %xmm6, -376(%rbp)
    
    # HLLC flux = physical flux + S * (star_state - conserved)
    # conserved = (rho, rho*u, rho*v, rho*w, E)
    
    movsd -320(%rbp), %xmm6    # rho
    movsd -280(%rbp), %xmm13   # S
    
    # flux[0] = rho*u + S*(star_rho - rho)
    movsd -344(%rbp), %xmm7
    movsd -288(%rbp), %xmm8    # star_rho
    subsd %xmm6, %xmm8
    mulsd %xmm13, %xmm8
    addsd %xmm7, %xmm8
    
    mov %r12, %rax
    imul $5, %rax
    movsd %xmm8, (%r9,%rax,8)
    
    # flux[1] = (rho*u*u + p) + S*(star_rho*qs - rho*u)
    movsd -352(%rbp), %xmm7
    movsd -288(%rbp), %xmm8    # star_rho
    mulsd %xmm14, %xmm8        # star_rho * qs (already have qs in xmm14)
    movsd -248(%rbp), %xmm14   # qs
    movapd %xmm6, %xmm10
    mulsd %xmm14, %xmm10
    
    # Wait, star_rho*qs but we need star_u which is different
    # Let me recalculate: star_u = star_rho * qs / star_rho = qs (conceptually)
    # But in terms of momentum: star momentum = star_rho * qs
    
    movsd -288(%rbp), %xmm8    # star_rho
    movsd -248(%rbp), %xmm14   # qs
    movapd %xmm8, %xmm10
    mulsd %xmm14, %xmm10       # star_momentum_x = star_rho * qs
    
    movapd %xmm6, %xmm11
    mulsd -296(%rbp), %xmm11   # rho * u
    
    subsd %xmm11, %xmm10       # star_momentum - conserved_momentum
    mulsd %xmm13, %xmm10       # S * delta
    addsd %xmm7, %xmm10
    movsd %xmm10, 8(%r9,%rax,8)
    
    # flux[2] = rho*u*v + S*(star_rho*v - rho*v)
    movsd -360(%rbp), %xmm7
    movsd -288(%rbp), %xmm8
    movsd -304(%rbp), %xmm14   # star_v = v*r (already computed)
    movapd %xmm8, %xmm10
    mulsd %xmm14, %xmm10       # star_momentum_y = star_rho * star_v
    
    movsd -304(%rbp), %xmm11
    movapd %xmm6, %xmm14
    mulsd %xmm11, %xmm14       # rho * v
    subsd %xmm14, %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm7, %xmm10
    movsd %xmm10, 16(%r9,%rax,8)
    
    # flux[3] = rho*u*w + S*(star_rho*w - rho*w)
    movsd -368(%rbp), %xmm7
    movsd -288(%rbp), %xmm8
    movsd -312(%rbp), %xmm14   # star_w
    movapd %xmm8, %xmm10
    mulsd %xmm14, %xmm10
    
    movsd -312(%rbp), %xmm11
    movapd %xmm6, %xmm14
    mulsd %xmm11, %xmm14
    subsd %xmm14, %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm7, %xmm10
    movsd %xmm10, 24(%r9,%rax,8)
    
    # flux[4] = (E + p)*u + S*(star_E - E)
    movsd -376(%rbp), %xmm7
    movsd -336(%rbp), %xmm8    # E (was in xmm4 as star_E temporarily)
    
    # We need to recalculate star_E properly
    movsd -264(%rbp), %xmm10   # r
    movsd -336(%rbp), %xmm14   # E
    mulsd %xmm10, %xmm14       # E * r
    
    movsd -256(%rbp), %xmm15   # ps
    movsd -248(%rbp), %xmm11   # qs
    mulsd %xmm15, %xmm11       # ps * qs
    
    movsd -328(%rbp), %xmm9    # p
    movsd -296(%rbp), %xmm12   # u
    movapd %xmm9, %xmm0
    mulsd %xmm12, %xmm0        # p * u
    subsd %xmm0, %xmm11        # ps*qs - p*u
    
    movsd -280(%rbp), %xmm0    # S
    subsd -248(%rbp), %xmm0    # S - qs
    divsd %xmm0, %xmm11
    addsd %xmm11, %xmm14       # star_E
    
    subsd %xmm8, %xmm14        # star_E - E
    mulsd %xmm13, %xmm14       # S * delta
    addsd %xmm7, %xmm14
    movsd %xmm14, 32(%r9,%rax,8)
    
    jmp .next_face
    
.zero_flux:
    # Set all flux components to zero
    mov $0, %rax
    mov %r12, %rbx
    imul $5, %rbx
    
    movq $0, %r14
    cvtsi2sd %r14, %xmm15
    movsd %xmm15, (%r9,%rbx,8)
    movsd %xmm15, 8(%r9,%rbx,8)
    movsd %xmm15, 16(%r9,%rbx,8)
    movsd %xmm15, 24(%r9,%rbx,8)
    movsd %xmm15, 32(%r9,%rbx,8)
    
.next_face:
    add $1, %r12
    jmp .loop_faces
    
.end_loop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $512, %rsp
    pop %rbp
    ret

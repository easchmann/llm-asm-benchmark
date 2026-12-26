.section .text
.globl spark_riemann

spark_riemann:
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux (passed on stack in some calling conventions, but here in r9)
    
    push %rbp
    mov %rsp, %rbp
    sub $768, %rsp           # Increased stack space
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    movsd %xmm0, -8(%rbp)    # Store tiny
    
    # Store 0.5 constant on stack
    mov $0x3fe0000000000000, %rax
    mov %rax, -416(%rbp)
    
    xor %r12, %r12           # f = 0
    
.loop_faces:
    cmp %r12, %rdi
    jle .end_loop
    
    # Load left state from qp (right face of cell f-1)
    mov %r12, %rax
    imul $56, %rax           # 7 doubles * 8 bytes
    
    movsd (%rdx,%rax), %xmm1     # rhoL
    movsd 8(%rdx,%rax), %xmm2    # uL
    movsd 16(%rdx,%rax), %xmm3   # vL
    movsd 24(%rdx,%rax), %xmm4   # wL
    movsd 32(%rdx,%rax), %xmm5   # pL
    movsd 40(%rdx,%rax), %xmm6   # gammaL
    movsd 48(%rdx,%rax), %xmm7   # eL
    
    # Load right state from qm (left face of cell f)
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%rsi,%rax), %xmm8     # rhoR
    movsd 8(%rsi,%rax), %xmm9    # uR
    movsd 16(%rsi,%rax), %xmm10  # vR
    movsd 24(%rsi,%rax), %xmm11  # wR
    movsd 32(%rsi,%rax), %xmm12  # pR
    movsd 40(%rsi,%rax), %xmm13  # gammaR
    movsd 48(%rsi,%rax), %xmm14  # eR
    
    movsd -8(%rbp), %xmm0    # tiny
    
    # Check tiny condition: if any rho or p in (0, tiny), set flux to zero
    xorpd %xmm15, %xmm15
    
    # rhoL check
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm0
    ja .zero_flux
    
    # rhoR check
    comisd %xmm15, %xmm8
    jbe .zero_flux
    comisd %xmm8, %xmm0
    ja .zero_flux
    
    # pL check
    comisd %xmm15, %xmm5
    jbe .zero_flux
    comisd %xmm5, %xmm0
    ja .zero_flux
    
    # pR check
    comisd %xmm15, %xmm12
    jbe .zero_flux
    comisd %xmm12, %xmm0
    ja .zero_flux
    
    # Store states on stack for later use
    movsd %xmm1, -16(%rbp)   # rhoL
    movsd %xmm2, -24(%rbp)   # uL
    movsd %xmm3, -32(%rbp)   # vL
    movsd %xmm4, -40(%rbp)   # wL
    movsd %xmm5, -48(%rbp)   # pL
    movsd %xmm6, -56(%rbp)   # gammaL
    movsd %xmm7, -64(%rbp)   # eL
    
    movsd %xmm8, -72(%rbp)   # rhoR
    movsd %xmm9, -80(%rbp)   # uR
    movsd %xmm10, -88(%rbp)  # vR
    movsd %xmm11, -96(%rbp)  # wR
    movsd %xmm12, -104(%rbp) # pR
    movsd %xmm13, -112(%rbp) # gammaR
    movsd %xmm14, -120(%rbp) # eR
    
    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    movapd %xmm6, %xmm15
    mulsd %xmm5, %xmm15
    divsd %xmm1, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -128(%rbp)  # cL
    
    # cR = sqrt(gammaR * pR / rhoR)
    movapd %xmm13, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm8, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -136(%rbp)  # cR
    
    # Compute total energy
    # EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + eL
    movapd %xmm2, %xmm15
    mulsd %xmm15, %xmm15     # uL^2
    movapd %xmm3, %xmm0
    mulsd %xmm0, %xmm0       # vL^2
    addsd %xmm0, %xmm15
    movapd %xmm4, %xmm0
    mulsd %xmm0, %xmm0       # wL^2
    addsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15      # rhoL * (u^2+v^2+w^2)
    movsd -416(%rbp), %xmm0  # 0.5
    mulsd %xmm0, %xmm15
    addsd %xmm7, %xmm15
    movsd %xmm15, -144(%rbp)  # EL
    
    # ER = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + eR
    movapd %xmm9, %xmm15
    mulsd %xmm15, %xmm15
    movapd %xmm10, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movapd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    mulsd %xmm8, %xmm15
    movsd -416(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm14, %xmm15
    movsd %xmm15, -152(%rbp)  # ER
    
    # Compute wave speeds
    # SL = min(uL - cL, uR - cR)
    movsd -128(%rbp), %xmm0   # cL
    movapd %xmm2, %xmm15
    subsd %xmm0, %xmm15       # uL - cL
    
    movsd -136(%rbp), %xmm0   # cR
    movapd %xmm9, %xmm14
    subsd %xmm0, %xmm14       # uR - cR
    
    comisd %xmm14, %xmm15
    jbe .sl_is_left_val
    movapd %xmm14, %xmm15
.sl_is_left_val:
    movsd %xmm15, -160(%rbp)  # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd -128(%rbp), %xmm0
    movapd %xmm2, %xmm15
    addsd %xmm0, %xmm15
    
    movsd -136(%rbp), %xmm0
    movapd %xmm9, %xmm14
    addsd %xmm0, %xmm14
    
    comisd %xmm14, %xmm15
    jae .sr_is_left_val
    movapd %xmm14, %xmm15
.sr_is_left_val:
    movsd %xmm15, -168(%rbp)  # SR
    
    # Check shock flags
    mov %r12, %rax
    mov (%rcx,%rax,8), %r13   # shock[f]
    mov %r12, %rax
    cmp $0, %rax
    je .shock_f_neg1
    dec %rax
    mov (%rcx,%rax,8), %r14   # shock[f-1]
    jmp .check_hybrid_flag
.shock_f_neg1:
    mov $0, %r14
    
.check_hybrid_flag:
    cmp $0, %r8
    je .use_hllc_solver
    cmp $0, %r13
    jne .use_hlle_solver
    cmp $0, %r14
    je .use_hllc_solver
    
.use_hlle_solver:
    # Compute conserved vectors
    movsd -16(%rbp), %xmm1    # rhoL
    movsd -24(%rbp), %xmm2    # uL
    movsd -32(%rbp), %xmm3    # vL
    movsd -40(%rbp), %xmm4    # wL
    movsd -48(%rbp), %xmm5    # pL
    movsd -144(%rbp), %xmm7   # EL
    
    # cons_L[0] = rhoL, cons_L[1] = rhoL*uL, cons_L[2] = rhoL*vL, cons_L[3] = rhoL*wL, cons_L[4] = EL
    movsd %xmm1, -176(%rbp)
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -184(%rbp)
    movapd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, -192(%rbp)
    movapd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, -200(%rbp)
    movsd %xmm7, -208(%rbp)
    
    movsd -72(%rbp), %xmm8    # rhoR
    movsd -80(%rbp), %xmm9    # uR
    movsd -88(%rbp), %xmm10   # vR
    movsd -96(%rbp), %xmm11   # wR
    movsd -104(%rbp), %xmm12  # pR
    movsd -152(%rbp), %xmm14  # ER
    
    movsd %xmm8, -216(%rbp)
    movapd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, -224(%rbp)
    movapd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, -232(%rbp)
    movapd %xmm8, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, -240(%rbp)
    movsd %xmm14, -248(%rbp)
    
    # Compute physical fluxes
    # flux_L[0] = rhoL*uL
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    # flux_L[1] = rhoL*uL*uL + pL
    movapd %xmm0, %xmm15
    mulsd -24(%rbp), %xmm15
    addsd -48(%rbp), %xmm15
    movsd %xmm15, -264(%rbp)
    # flux_L[2] = rhoL*uL*vL
    movapd %xmm0, %xmm15
    mulsd -32(%rbp), %xmm15
    movsd %xmm15, -272(%rbp)
    # flux_L[3] = rhoL*uL*wL
    movapd %xmm0, %xmm15
    mulsd -40(%rbp), %xmm15
    movsd %xmm15, -280(%rbp)
    # flux_L[4] = (EL + pL)*uL
    movsd -144(%rbp), %xmm15
    addsd -48(%rbp), %xmm15
    mulsd -24(%rbp), %xmm15
    movsd %xmm15, -288(%rbp)
    
    # flux_R[0] = rhoR*uR
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)
    # flux_R[1] = rhoR*uR*uR + pR
    movapd %xmm0, %xmm15
    mulsd -80(%rbp), %xmm15
    addsd -104(%rbp), %xmm15
    movsd %xmm15, -304(%rbp)
    # flux_R[2] = rhoR*uR*vR
    movapd %xmm0, %xmm15
    mulsd -88(%rbp), %xmm15
    movsd %xmm15, -312(%rbp)
    # flux_R[3] = rhoR*uR*wR
    movapd %xmm0, %xmm15
    mulsd -96(%rbp), %xmm15
    movsd %xmm15, -320(%rbp)
    # flux_R[4] = (ER + pR)*uR
    movsd -152(%rbp), %xmm15
    addsd -104(%rbp), %xmm15
    mulsd -80(%rbp), %xmm15
    movsd %xmm15, -328(%rbp)
    
    movsd -160(%rbp), %xmm13  # SL
    movsd -168(%rbp), %xmm14  # SR
    
    xorpd %xmm15, %xmm15
    
    # HLLE: if SL > 0 use left, if SR < 0 use right, else (SR*FL - SL*FR + SR*SL*(CR - CL))/(SR-SL)
    comisd %xmm15, %xmm13
    jbe .hlle_check_sr
    
    # SL > 0: use left flux
    mov %r12, %rax
    imul $5, %rax
    movsd -256(%rbp), %xmm0
    movsd %xmm0, (%r9,%rax,8)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 8(%r9,%rax,8)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 16(%r9,%rax,8)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 24(%r9,%rax,8)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 32(%r9,%rax,8)
    jmp .next_face
    
.hlle_check_sr:
    comisd %xmm15, %xmm14
    jae .hlle_intermed
    
    # SR < 0: use right flux
    mov %r12, %rax
    imul $5, %rax
    movsd -296(%rbp), %xmm0
    movsd %xmm0, (%r9,%rax,8)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 8(%r9,%rax,8)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 16(%r9,%rax,8)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 24(%r9,%rax,8)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 32(%r9,%rax,8)
    jmp .next_face
    
.hlle_intermed:
    # (SR * FL - SL * FR + SR * SL * (CR - CL)) / (SR - SL)
    movsd -160(%rbp), %xmm13  # SL
    movsd -168(%rbp), %xmm14  # SR
    
    # Compute for each component
    movsd %xmm14, %xmm0
    subsd %xmm13, %xmm0       # SR - SL
    
    # Component 0: mass
    movsd %xmm14, %xmm1       # SR
    mulsd -256(%rbp), %xmm1   # SR * FL[0]
    movsd %xmm13, %xmm2       # SL
    mulsd -296(%rbp), %xmm2   # SL * FR[0]
    subsd %xmm2, %xmm1        # SR*FL[0] - SL*FR[0]
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2       # SR * SL
    movsd -216(%rbp), %xmm3   # rhoR
    subsd -176(%rbp), %xmm3   # rhoR - rhoL
    mulsd %xmm2, %xmm3        # SR*SL*(rhoR - rhoL)
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    
    mov %r12, %rax
    imul $5, %rax
    movsd %xmm1, (%r9,%rax,8)
    
    # Component 1: x-momentum
    movsd %xmm14, %xmm1
    mulsd -264(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -304(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -224(%rbp), %xmm3
    subsd -184(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 8(%r9,%rax,8)
    
    # Component 2: y-momentum
    movsd %xmm14, %xmm1
    mulsd -272(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -312(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -232(%rbp), %xmm3
    subsd -192(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%r9,%rax,8)
    
    # Component 3: z-momentum
    movsd %xmm14, %xmm1
    mulsd -280(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -320(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -240(%rbp), %xmm3
    subsd -200(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 24(%r9,%rax,8)
    
    # Component 4: energy
    movsd %xmm14, %xmm1
    mulsd -288(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -328(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -248(%rbp), %xmm3
    subsd -208(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9,%rax,8)
    
    jmp .next_face
    
.use_hllc_solver:
    movsd -160(%rbp), %xmm13  # SL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm13
    jbe .hllc_compute_qs
    
    # SL >= 0: use left physical flux
    mov %r12, %rax
    imul $5, %rax
    
    movsd -16(%rbp), %xmm1    # rhoL
    movsd -24(%rbp), %xmm2    # uL
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    mulsd %xmm2, %xmm15
    addsd -48(%rbp), %xmm15
    movsd %xmm15, 8(%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    movsd -32(%rbp), %xmm3
    mulsd %xmm3, %xmm15
    movsd %xmm15, 16(%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm15
    movsd %xmm15, 24(%r9,%rax,8)
    
    movsd -144(%rbp), %xmm15
    addsd -48(%rbp), %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 32(%r9,%rax,8)
    
    jmp .next_face
    
.hllc_compute_qs:
    # qs = (rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR) / (rhoR*(SR - uR) - rhoL*(SL - uL))
    
    movsd -72(%rbp), %xmm8    # rhoR
    movsd -80(%rbp), %xmm9    # uR
    movsd -168(%rbp), %xmm14  # SR
    
    movsd -16(%rbp), %xmm1    # rhoL
    movsd -24(%rbp), %xmm2    # uL
    movsd -160(%rbp), %xmm13  # SL
    
    # Numerator
    movapd %xmm8, %xmm0
    mulsd %xmm9, %xmm0        # rhoR * uR
    movapd %xmm14, %xmm15
    subsd %xmm9, %xmm15       # SR - uR
    mulsd %xmm0, %xmm15       # rhoR*uR*(SR - uR)
    
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0        # rhoL * uL
    movapd %xmm13, %xmm3
    subsd %xmm2, %xmm3        # SL - uL
    mulsd %xmm0, %xmm3        # rhoL*uL*(SL - uL)
    subsd %xmm3, %xmm15
    
    addsd -48(%rbp), %xmm15   # + pL
    subsd -104(%rbp), %xmm15  # - pR
    movsd %xmm15, -336(%rbp)  # numerator
    
    # Denominator
    movapd %xmm8, %xmm0
    movapd %xmm14, %xmm15
    subsd %xmm9, %xmm15
    mulsd %xmm0, %xmm15
    
    movapd %xmm1, %xmm0
    movapd %xmm13, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm15
    movsd %xmm15, -344(%rbp)  # denominator
    
    movsd -336(%rbp), %xmm15
    divsd -344(%rbp), %xmm15
    movsd %xmm15, -352(%rbp)  # qs
    
    # ps = rhoL*(SL - uL)*(qs - uL) + pL
    movapd %xmm1, %xmm0
    movapd %xmm13, %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm0, %xmm15
    
    movsd -352(%rbp), %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm15, %xmm3
    addsd -48(%rbp), %xmm3
    movsd %xmm3, -360(%rbp)   # ps
    
    # Check which side
    movsd -352(%rbp), %xmm15  # qs
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm15
    jbe .hllc_qs_negative
    
    # qs >= 0: use left side
    movapd %xmm13, %xmm0
    subsd %xmm2, %xmm0        # SL - uL
    movapd %xmm13, %xmm15
    subsd -352(%rbp), %xmm15  # SL - qs
    divsd %xmm15, %xmm0       # r
    
    movsd %xmm0, -368(%rbp)   # r
    movsd %xmm13, -376(%rbp)  # S = SL
    movq $0, -384(%rbp)       # side_flag = 0 (left)
    
    # Compute star state conserved vector and flux
    movsd -16(%rbp), %xmm1    # rhoL
    movsd -24(%rbp), %xmm2    # uL
    movsd -32(%rbp), %xmm3    # vL
    movsd -40(%rbp), %xmm4    # wL
    movsd -48(%rbp), %xmm5    # pL
    movsd -144(%rbp), %xmm7   # EL
    
    jmp .hllc_compute_star
    
.hllc_qs_negative:
    movsd -168(%rbp), %xmm14  # SR
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jb .hllc_use_right_flux
    
    # qs < 0 and SR >= 0: use right side
    movapd %xmm14, %xmm0
    subsd %xmm9, %xmm0        # SR - uR
    movapd %xmm14, %xmm15
    subsd -352(%rbp), %xmm15  # SR - qs
    divsd %xmm15, %xmm0       # r
    
    movsd %xmm0, -368(%rbp)   # r
    movsd %xmm14, -376(%rbp)  # S = SR
    movq $1, -384(%rbp)       # side_flag = 1 (right)
    
    movsd -72(%rbp), %xmm1    # rhoR
    movsd -80(%rbp), %xmm2    # uR
    movsd -88(%rbp), %xmm3    # vR
    movsd -96(%rbp), %xmm4    # wR
    movsd -104(%rbp), %xmm5   # pR
    movsd -152(%rbp), %xmm7   # ER
    
    jmp .hllc_compute_star
    
.hllc_use_right_flux:
    # SR < 0: use right physical flux
    mov %r12, %rax
    imul $5, %rax
    
    movsd -72(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    mulsd %xmm2, %xmm15
    addsd -104(%rbp), %xmm15
    movsd %xmm15, 8(%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm15
    movsd %xmm15, 16(%r9,%rax,8)
    
    movapd %xmm0, %xmm15
    movsd -96(%rbp), %xmm4
    mulsd %xmm4, %xmm15
    movsd %xmm15, 24(%r9,%rax,8)
    
    movsd -152(%rbp), %xmm15
    addsd -104(%rbp), %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 32(%r9,%rax,8)
    
    jmp .next_face
    
.hllc_compute_star:
    # rho, u, v, w, p, E stored in xmm1-7
    # r in -368(%rbp), S in -376(%rbp)
    
    movsd -368(%rbp), %xmm0   # r
    movsd -352(%rbp), %xmm15  # qs
    
    # star_rho = rho * r
    movapd %xmm1, %xmm6
    mulsd %xmm0, %xmm6        # star_rho
    
    # star_u = qs (but stored as star_rho_u for momentum)
    movapd %xmm6, %xmm8
    mulsd %xmm15, %xmm8       # star_rho * qs
    
    # star_v = v * r
    movapd %xmm3, %xmm9
    mulsd %xmm0, %xmm9        # star_v * star_rho
    
    # star_w = w * r
    movapd %xmm4, %xmm10
    mulsd %xmm0, %xmm10       # star_w * star_rho
    
    # star_E = E*r + (ps*qs - p*u) / (S - qs)
    movapd %xmm7, %xmm11
    mulsd %xmm0, %xmm11       # E * r
    
    movsd -360(%rbp), %xmm14  # ps
    movapd %xmm14, %xmm12
    mulsd %xmm15, %xmm12      # ps * qs
    
    movapd %xmm5, %xmm13
    mulsd %xmm2, %xmm13       # p * u
    subsd %xmm13, %xmm12      # ps*qs - p*u
    
    movsd -376(%rbp), %xmm13  # S
    movapd %xmm13, %xmm14
    subsd %xmm15, %xmm14      # S - qs
    divsd %xmm14, %xmm12
    addsd %xmm12, %xmm11      # star_E
    
    # Compute physical flux from this side
    # flux_base = (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E+p)*u)
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0        # rho*u
    
    movsd %xmm0, -392(%rbp)   # flux_base[0]
    
    movapd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm5, %xmm12
    movsd %xmm12, -400(%rbp)  # flux_base[1]
    
    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, -408(%rbp)  # flux_base[2]
    
    movapd %xmm0, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -416(%rbp)  # flux_base[3]
    
    movapd %xmm7, %xmm12
    addsd %xmm5, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, -424(%rbp)  # flux_base[4]
    
    # Compute conserved from this side
    movapd %xmm1, %xmm14
    mulsd %xmm2, %xmm14       # rho*u
    
    movapd %xmm1, %xmm12
    mulsd %xmm3, %xmm12       # rho*v
    
    movapd %xmm1, %xmm13
    mulsd %xmm4, %xmm13       # rho*w
    
    # HLLC flux = physical + S * (star_state - conserved)
    mov %r12, %rax
    imul $5, %rax
    
    # flux[0] = rho*u + S*(star_rho - rho)
    movsd -392(%rbp), %xmm0
    movsd -376(%rbp), %xmm15  # S
    movapd %xmm6, %xmm11
    subsd %xmm1, %xmm11       # star_rho - rho
    mulsd %xmm15, %xmm11
    addsd %xmm0, %xmm11
    movsd %xmm11, (%r9,%rax,8)
    
    # flux[1] = (rho*u*u + p) + S*(star_rho*qs - rho*u)
    movsd -400(%rbp), %xmm0
    movapd %xmm8, %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm15, %xmm11
    addsd %xmm0, %xmm11
    movsd %xmm11, 8(%r9,%rax,8)
    
    # flux[2] = rho*u*v + S*(star_rho*star_v/star_rho - rho*v) = rho*u*v + S*(star_v - rho*v)
    movsd -408(%rbp), %xmm0
    movapd %xmm9, %xmm11
    subsd %xmm12, %xmm11
    mulsd %xmm15, %xmm11
    addsd %xmm0, %xmm11
    movsd %xmm11, 16(%r9,%rax,8)
    
    # flux[3] = rho*u*w + S*(star_w - rho*w)
    movsd -416(%rbp), %xmm0
    movapd %xmm10, %xmm11
    subsd %xmm13, %xmm11
    mulsd %xmm15, %xmm11
    addsd %xmm0, %xmm11
    movsd %xmm11, 24(%r9,%rax,8)
    
    # flux[4] = (E+p)*u + S*(star_E - E)
    movsd -424(%rbp), %xmm0
    movapd %xmm11, %xmm12
    subsd %xmm7, %xmm11       # star_E - E
    mulsd %xmm15, %xmm11
    addsd %xmm0, %xmm11
    movsd %xmm11, 32(%r9,%rax,8)
    
    jmp .next_face
    
.zero_flux:
    mov %r12, %rax
    imul $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    movsd %xmm0, 8(%r9,%rax,8)
    movsd %xmm0, 16(%r9,%rax,8)
    movsd %xmm0, 24(%r9,%rax,8)
    movsd %xmm0, 32(%r9,%rax,8)
    
.next_face:
    add $1, %r12
    jmp .loop_faces
    
.end_loop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $768, %rsp
    pop %rbp
    ret

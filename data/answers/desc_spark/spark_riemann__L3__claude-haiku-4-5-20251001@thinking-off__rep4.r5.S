.section .text
.globl spark_riemann

spark_riemann:
    # rdi = n
    # rsi = qm (left-face states)
    # rdx = qp (right-face states)
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    movsd %xmm0, -8(%rbp)     # Store tiny
    
    # Store 0.5 constant
    mov $0x3fe0000000000000, %rax
    mov %rax, -16(%rbp)
    
    xor %r12, %r12            # f = 0
    
.loop_faces:
    cmp %r12, %rdi
    jl .end_loop
    
    # Load left state from qp[7*(f)] (right face of cell f-1)
    # For face f, left state is at qp, right state is at qm[7*(f+1)]
    mov %r12, %rax
    imul $7, %rax
    shl $3, %rax
    
    movsd (%rdx,%rax), %xmm1      # rhoL
    movsd 8(%rdx,%rax), %xmm2     # uL
    movsd 16(%rdx,%rax), %xmm3    # vL
    movsd 24(%rdx,%rax), %xmm4    # wL
    movsd 32(%rdx,%rax), %xmm5    # pL
    movsd 40(%rdx,%rax), %xmm6    # gammaL
    movsd 48(%rdx,%rax), %xmm7    # eL
    
    # Load right state from qm[7*(f+1)] (left face of cell f)
    mov %r12, %rax
    add $1, %rax
    imul $7, %rax
    shl $3, %rax
    
    movsd (%rsi,%rax), %xmm8      # rhoR
    movsd 8(%rsi,%rax), %xmm9     # uR
    movsd 16(%rsi,%rax), %xmm10   # vR
    movsd 24(%rsi,%rax), %xmm11   # wR
    movsd 32(%rsi,%rax), %xmm12   # pR
    movsd 40(%rsi,%rax), %xmm13   # gammaR
    movsd 48(%rsi,%rax), %xmm14   # eR
    
    movsd -8(%rbp), %xmm0     # tiny
    xorpd %xmm15, %xmm15
    
    # Check tiny condition - if any density or pressure is in (0, tiny), set flux to zero
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm0
    ja .zero_flux
    
    comisd %xmm15, %xmm8
    jbe .zero_flux
    comisd %xmm8, %xmm0
    ja .zero_flux
    
    comisd %xmm15, %xmm5
    jbe .zero_flux
    comisd %xmm5, %xmm0
    ja .zero_flux
    
    comisd %xmm15, %xmm12
    jbe .zero_flux
    comisd %xmm12, %xmm0
    ja .zero_flux
    
    # Store states for later use
    movsd %xmm1, -24(%rbp)    # rhoL
    movsd %xmm2, -32(%rbp)    # uL
    movsd %xmm3, -40(%rbp)    # vL
    movsd %xmm4, -48(%rbp)    # wL
    movsd %xmm5, -56(%rbp)    # pL
    movsd %xmm6, -64(%rbp)    # gammaL
    movsd %xmm7, -72(%rbp)    # eL
    
    movsd %xmm8, -80(%rbp)    # rhoR
    movsd %xmm9, -88(%rbp)    # uR
    movsd %xmm10, -96(%rbp)   # vR
    movsd %xmm11, -104(%rbp)  # wR
    movsd %xmm12, -112(%rbp)  # pR
    movsd %xmm13, -120(%rbp)  # gammaR
    movsd %xmm14, -128(%rbp)  # eR
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movapd %xmm6, %xmm15
    mulsd %xmm5, %xmm15
    divsd %xmm1, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -136(%rbp)  # cL
    
    movapd %xmm13, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm8, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -144(%rbp)  # cR
    
    # Compute total energy: E = 0.5 * rho * (u^2 + v^2 + w^2) + e
    movapd %xmm2, %xmm15
    mulsd %xmm15, %xmm15      # uL^2
    movapd %xmm3, %xmm0
    mulsd %xmm0, %xmm0        # vL^2
    addsd %xmm0, %xmm15
    movapd %xmm4, %xmm0
    mulsd %xmm0, %xmm0        # wL^2
    addsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    movsd -16(%rbp), %xmm0    # 0.5
    mulsd %xmm0, %xmm15
    addsd %xmm7, %xmm15
    movsd %xmm15, -152(%rbp)  # EL
    
    movapd %xmm9, %xmm15
    mulsd %xmm15, %xmm15
    movapd %xmm10, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movapd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    mulsd %xmm8, %xmm15
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm14, %xmm15
    movsd %xmm15, -160(%rbp)  # ER
    
    # Compute wave speeds: SL = min(uL - cL, uR - cR), SR = max(uL + cL, uR + cR)
    movsd -136(%rbp), %xmm0   # cL
    movapd %xmm2, %xmm15
    subsd %xmm0, %xmm15       # uL - cL
    
    movsd -144(%rbp), %xmm0   # cR
    movapd %xmm9, %xmm14
    subsd %xmm0, %xmm14       # uR - cR
    
    comisd %xmm14, %xmm15
    jbe .sl_is_left
    movapd %xmm14, %xmm15
.sl_is_left:
    movsd %xmm15, -168(%rbp)  # SL
    
    movsd -136(%rbp), %xmm0
    movapd %xmm2, %xmm15
    addsd %xmm0, %xmm15
    
    movsd -144(%rbp), %xmm0
    movapd %xmm9, %xmm14
    addsd %xmm0, %xmm14
    
    comisd %xmm14, %xmm15
    jae .sr_is_left
    movapd %xmm14, %xmm15
.sr_is_left:
    movsd %xmm15, -176(%rbp)  # SR
    
    # Check shock flags
    # shock[f] is for cell f-1, shock[f+1] is for cell f
    mov $0, %r13              # shock flag for cell f-1
    mov $0, %r14              # shock flag for cell f
    
    cmp $0, %r12
    je .skip_shock_left
    mov %r12, %rax
    mov (%rcx,%rax,8), %r13   # shock[f] for cell f-1
    
.skip_shock_left:
    mov %r12, %rax
    add $1, %rax
    mov (%rcx,%rax,8), %r14   # shock[f+1] for cell f
    
    # Check if we should use HLLE
    cmp $0, %r8
    je .use_hllc
    cmp $0, %r13
    jne .use_hlle
    cmp $0, %r14
    je .use_hllc
    
.use_hlle:
    # HLLE solver
    movsd -24(%rbp), %xmm1    # rhoL
    movsd -32(%rbp), %xmm2    # uL
    movsd -40(%rbp), %xmm3    # vL
    movsd -48(%rbp), %xmm4    # wL
    movsd -56(%rbp), %xmm5    # pL
    movsd -152(%rbp), %xmm7   # EL
    
    movsd -80(%rbp), %xmm8    # rhoR
    movsd -88(%rbp), %xmm9    # uR
    movsd -96(%rbp), %xmm10   # vR
    movsd -104(%rbp), %xmm11  # wR
    movsd -112(%rbp), %xmm12  # pR
    movsd -160(%rbp), %xmm14  # ER
    
    # Compute left physical flux: (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0        # rhoL*uL
    movsd %xmm0, -184(%rbp)   # flux_mass_L
    
    movapd %xmm0, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, -192(%rbp)  # flux_u_L
    
    movapd %xmm0, %xmm15
    mulsd %xmm3, %xmm15
    movsd %xmm15, -200(%rbp)  # flux_v_L
    
    movapd %xmm0, %xmm15
    mulsd %xmm4, %xmm15
    movsd %xmm15, -208(%rbp)  # flux_w_L
    
    movapd %xmm7, %xmm15
    addsd %xmm5, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, -216(%rbp)  # flux_e_L
    
    # Compute right physical flux
    movapd %xmm8, %xmm0
    mulsd %xmm9, %xmm0        # rhoR*uR
    movsd %xmm0, -224(%rbp)   # flux_mass_R
    
    movapd %xmm0, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm12, %xmm15
    movsd %xmm15, -232(%rbp)  # flux_u_R
    
    movapd %xmm0, %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm15, -240(%rbp)  # flux_v_R
    
    movapd %xmm0, %xmm15
    mulsd %xmm11, %xmm15
    movsd %xmm15, -248(%rbp)  # flux_w_R
    
    movapd %xmm14, %xmm15
    addsd %xmm12, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, -256(%rbp)  # flux_e_R
    
    movsd -168(%rbp), %xmm13  # SL
    movsd -176(%rbp), %xmm14  # SR
    
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm13
    jbe .hlle_check_sr
    
    # SL > 0: use left flux
    mov %r12, %rax
    imul $5, %rax
    movsd -184(%rbp), %xmm0
    movsd %xmm0, (%r9,%rax,8)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 8(%r9,%rax,8)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 16(%r9,%rax,8)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 24(%r9,%rax,8)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 32(%r9,%rax,8)
    jmp .next_face
    
.hlle_check_sr:
    comisd %xmm15, %xmm14
    jae .hlle_mixed
    
    # SR < 0: use right flux
    mov %r12, %rax
    imul $5, %rax
    movsd -224(%rbp), %xmm0
    movsd %xmm0, (%r9,%rax,8)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 8(%r9,%rax,8)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 16(%r9,%rax,8)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 24(%r9,%rax,8)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 32(%r9,%rax,8)
    jmp .next_face
    
.hlle_mixed:
    # (SR*FL - SL*FR + SR*SL*(CR - CL)) / (SR - SL)
    movsd -168(%rbp), %xmm13  # SL
    movsd -176(%rbp), %xmm14  # SR
    movsd %xmm14, %xmm0
    subsd %xmm13, %xmm0       # denominator: SR - SL
    
    mov %r12, %rax
    imul $5, %rax
    
    # Component 0: mass
    movsd %xmm14, %xmm1
    mulsd -184(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -224(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -80(%rbp), %xmm3
    subsd -24(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rax,8)
    
    # Component 1: x-momentum
    movsd %xmm14, %xmm1
    mulsd -192(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -232(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -80(%rbp), %xmm3
    mulsd -88(%rbp), %xmm3
    subsd -24(%rbp), %xmm4
    mulsd -32(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 8(%r9,%rax,8)
    
    # Component 2: y-momentum
    movsd %xmm14, %xmm1
    mulsd -200(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -240(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -80(%rbp), %xmm3
    mulsd -96(%rbp), %xmm3
    subsd -24(%rbp), %xmm4
    mulsd -40(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%r9,%rax,8)
    
    # Component 3: z-momentum
    movsd %xmm14, %xmm1
    mulsd -208(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -248(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -80(%rbp), %xmm3
    mulsd -104(%rbp), %xmm3
    subsd -24(%rbp), %xmm4
    mulsd -48(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 24(%r9,%rax,8)
    
    # Component 4: energy
    movsd %xmm14, %xmm1
    mulsd -216(%rbp), %xmm1
    movsd %xmm13, %xmm2
    mulsd -256(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm13, %xmm2
    movsd -160(%rbp), %xmm3
    subsd -152(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9,%rax,8)
    
    jmp .next_face
    
.use_hllc:
    movsd -168(%rbp), %xmm13  # SL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm13
    jbe .hllc_compute_qs
    
    # SL >= 0: use left physical flux
    mov %r12, %rax
    imul $5, %rax
    
    movsd -24(%rbp), %xmm1    # rhoL
    movsd -32(%rbp), %xmm2    # uL
    movsd -40(%rbp), %xmm3    # vL
    movsd -48(%rbp), %xmm4    # wL
    movsd -56(%rbp), %xmm5    # pL
    movsd -152(%rbp), %xmm7   # EL
    
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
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
    
    movapd %xmm7, %xmm15
    addsd %xmm5, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 32(%r9,%rax,8)
    
    jmp .next_face
    
.hllc_compute_qs:
    # qs = (rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR) / (rhoR*(SR - uR) - rhoL*(SL - uL))
    
    movsd -80(%rbp), %xmm8    # rhoR
    movsd -88(%rbp), %xmm9    # uR
    movsd -176(%rbp), %xmm14  # SR
    
    movsd -24(%rbp), %xmm1    # rhoL
    movsd -32(%rbp), %xmm2    # uL
    movsd -168(%rbp), %xmm13  # SL
    
    # Numerator: rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR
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
    
    addsd -56(%rbp), %xmm15   # + pL
    subsd -112(%rbp), %xmm15  # - pR
    movsd %xmm15, -264(%rbp)  # numerator
    
    # Denominator: rhoR*(SR - uR) - rhoL*(SL - uL)
    movapd %xmm8, %xmm0
    movapd %xmm14, %xmm15
    subsd %xmm9, %xmm15
    mulsd %xmm0, %xmm15
    
    movapd %xmm1, %xmm0
    movapd %xmm13, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm15
    movsd %xmm15, -272(%rbp)  # denominator
    
    movsd -264(%rbp), %xmm15
    divsd -272(%rbp), %xmm15
    movsd %xmm15, -280(%rbp)  # qs
    
    # ps = rhoL*(SL - uL)*(qs - uL) + pL
    movapd %xmm1, %xmm0
    movapd %xmm13, %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm0, %xmm15       # rhoL*(SL - uL)
    
    movsd -280(%rbp), %xmm3
    subsd %xmm2, %xmm3        # qs - uL
    mulsd %xmm15, %xmm3
    addsd -56(%rbp), %xmm3
    movsd %xmm3, -288(%rbp)   # ps
    
    # Check which side
    movsd -280(%rbp), %xmm15  # qs
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm15
    jbe .hllc_qs_neg
    
    # qs >= 0: use left side
    movsd -168(%rbp), %xmm0   # SL
    movsd -32(%rbp), %xmm1    # uL
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2        # SL - uL
    movapd %xmm0, %xmm14
    subsd %xmm15, %xmm14      # SL - qs
    divsd %xmm14, %xmm2       # r = (SL - uL) / (SL - qs)
    
    movsd %xmm2, -296(%rbp)   # r
    movsd %xmm0, -304(%rbp)   # S = SL
    
    movsd -24(%rbp), %xmm1    # rhoL
    movsd -32(%rbp), %xmm2    # uL
    movsd -40(%rbp), %xmm3    # vL
    movsd -48(%rbp), %xmm4    # wL
    movsd -56(%rbp), %xmm5    # pL
    movsd -152(%rbp), %xmm7   # EL
    
    jmp .hllc_compute_flux
    
.hllc_qs_neg:
    movsd -176(%rbp), %xmm14  # SR
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm14
    jb .hllc_use_right
    
    # qs < 0 and SR >= 0: use right side
    movsd -88(%rbp), %xmm1    # uR
    movapd %xmm14, %xmm2
    subsd %xmm1, %xmm2        # SR - uR
    movapd %xmm14, %xmm15
    subsd -280(%rbp), %xmm15  # SR - qs
    divsd %xmm15, %xmm2       # r = (SR - uR) / (SR - qs)
    
    movsd %xmm2, -296(%rbp)   # r
    movsd %xmm14, -304(%rbp)  # S = SR
    
    movsd -80(%rbp), %xmm1    # rhoR
    movsd -88(%rbp), %xmm2    # uR
    movsd -96(%rbp), %xmm3    # vR
    movsd -104(%rbp), %xmm4   # wR
    movsd -112(%rbp), %xmm5   # pR
    movsd -160(%rbp), %xmm7   # ER
    
    jmp .hllc_compute_flux
    
.hllc_use_right:
    # SR < 0: use right physical flux
    mov %r12, %rax
    imul $5, %rax
    
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    movsd -112(%rbp), %xmm5
    movsd -160(%rbp), %xmm7
    
    movapd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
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
    
    movapd %xmm7, %xmm15
    addsd %xmm5, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 32(%r9,%rax,8)
    
    jmp .next_face
    
.hllc_compute_flux:
    # rho in xmm1, u in xmm2, v in xmm3, w in xmm4, p in xmm5, E in xmm7
    # r in -296(%rbp), S in -304(%rbp), qs in -280(%rbp), ps in -288(%rbp)
    
    movsd -296(%rbp), %xmm0   # r
    movsd -280(%rbp), %xmm15  # qs
    movsd -304(%rbp), %xmm14  # S
    
    # Conserved state (from this side)
    movapd %xmm1, %xmm6
    mulsd %xmm0, %xmm6        # rho*r (star_rho)
    
    movapd %xmm1, %xmm8
    mulsd %xmm2, %xmm8        # rho*u
    
    movapd %xmm1, %xmm9
    mulsd %xmm3, %xmm9        # rho*v
    
    movapd %xmm1, %xmm10
    mulsd %xmm4, %xmm10       # rho*w
    
    # Physical flux from this side: (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    movapd %xmm8, %xmm11      # rho*u
    movsd %xmm11, -312(%rbp)
    
    movapd %xmm11, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm5, %xmm12
    movsd %xmm12, -320(%rbp)  # rho*u*u + p
    
    movapd %xmm11, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, -328(%rbp)  # rho*u*v
    
    movapd %xmm11, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -336(%rbp)  # rho*u*w
    
    movapd %xmm7, %xmm12
    addsd %xmm5, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, -344(%rbp)  # (E+p)*u
    
    # Star state conserved vector
    movapd %xmm6, %xmm12
    mulsd %xmm15, %xmm12      # star_rho * qs
    movsd %xmm12, -352(%rbp)  # star conserved[1]
    
    movapd %xmm6, %xmm13
    mulsd %xmm3, %xmm13       # star_rho * v
    movsd %xmm13, -360(%rbp)  # star conserved[2]
    
    movapd %xmm6, %xmm11
    mulsd %xmm4, %xmm11       # star_rho * w
    movsd %xmm11, -368(%rbp)  # star conserved[3]
    
    # star_E = E*r + (ps*qs - p*u)/(S - qs)
    movapd %xmm7, %xmm11
    mulsd %xmm0, %xmm11       # E*r
    
    movsd -288(%rbp), %xmm0   # ps
    movapd %xmm0, %xmm3
    mulsd %xmm15, %xmm3       # ps*qs
    movapd %xmm5, %xmm4
    mulsd %xmm2, %xmm4        # p*u
    subsd %xmm4, %xmm3        # ps*qs - p*u
    
    movapd %xmm14, %xmm4
    subsd %xmm15, %xmm4       # S - qs
    divsd %xmm4, %xmm3
    addsd %xmm3, %xmm11       # star_E
    movsd %xmm11, -376(%rbp)  # star conserved[4]
    
    # Compute HLLC flux
    mov %r12, %rax
    imul $5, %rax
    
    # flux[0] = rho*u + S*(star_rho - rho)
    movsd -312(%rbp), %xmm0
    movapd %xmm6, %xmm3
    subsd %xmm1, %xmm3        # star_rho - rho
    mulsd %xmm14, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%r9,%rax,8)
    
    # flux[1] = (rho*u*u+p) + S*(star_rho*qs - rho*u)
    movsd -320(%rbp), %xmm0
    movsd -352(%rbp), %xmm3
    subsd %xmm8, %xmm3        # star conserved[1] - rho*u
    mulsd %xmm14, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, 8(%r9,%rax,8)
    
    # flux[2] = rho*u*v + S*(star_rho*v - rho*v)
    movsd -328(%rbp), %xmm0
    movsd -360(%rbp), %xmm3
    subsd %xmm9, %xmm3        # star conserved[2] - rho*v
    mulsd %xmm14, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, 16(%r9,%rax,8)
    
    # flux[3] = rho*u*w + S*(star_rho*w - rho*w)
    movsd -336(%rbp), %xmm0
    movsd -368(%rbp), %xmm3
    subsd %xmm10, %xmm3       # star conserved[3] - rho*w
    mulsd %xmm14, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, 24(%r9,%rax,8)
    
    # flux[4] = (E+p)*u + S*(star_E - E)
    movsd -344(%rbp), %xmm0
    movsd -376(%rbp), %xmm3
    subsd %xmm7, %xmm3        # star_E - E
    mulsd %xmm14, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, 32(%r9,%rax,8)
    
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
    add $512, %rsp
    pop %rbp
    ret
